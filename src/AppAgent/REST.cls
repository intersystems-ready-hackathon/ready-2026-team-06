Include (%AI, %occStatus)

/// REST API endpoint that exposes the AppAgent as an HTTP service.
/// 
/// Base URL: /csp/appagent
/// 
/// Endpoints:
///   GET  /health              — confirm the service is running
///   GET  /namespaces          — list all available IRIS namespaces
///   GET  /list?type=X&namespace=Y — list productions, DTLs, or BPLs in a namespace
///   POST /chat                — send a message and get a text response
///   POST /document            — generate and download a documentation file
/// 
/// Supported document types: production, dtl, bpl
/// Supported formats: txt, pdf, docx
Class AppAgent.REST Extends %CSP.REST
{

Parameter HandleCorsRequest = 1;

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
    <Route Url="/health"           Method="GET"  Call="Health"/>
    <Route Url="/namespaces"       Method="GET"  Call="Namespaces"/>
    <Route Url="/list"             Method="GET"  Call="List"/>
    <Route Url="/chat"             Method="POST" Call="Chat"/>
    <Route Url="/preview"          Method="POST" Call="Preview"/>
    <Route Url="/upload-template"  Method="POST" Call="UploadTemplate"/>
    <Route Url="/document"         Method="POST" Call="Document"/>
</Routes>
}

ClassMethod OnPreDispatch(pUrl As %String, pMethod As %String, ByRef pContinue As %Boolean) As %Status
{
	Do %response.SetHeader("Access-Control-Allow-Origin", "*")
	Do %response.SetHeader("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
	Do %response.SetHeader("Access-Control-Allow-Headers", "Content-Type, Authorization")
	If pMethod = "OPTIONS" {
		Set pContinue = 0
		Quit $$$OK
	}
	Quit $$$OK
}

/// Health check — confirms the service is running
ClassMethod Health() As %Status
{
	Set %response.ContentType = "application/json"
	Write {"status": "ok", "service": "AppAgent REST API"}.%ToJSON()
	Quit $$$OK
}

/// Returns all available IRIS namespaces for the UI namespace selector
ClassMethod Namespaces() As %Status
{
	Set %response.ContentType = "application/json"
	Set result = {"namespaces": []}

	New $NAMESPACE
	Set $NAMESPACE = "%SYS"
	Do ##class(%SYS.Namespace).ListAll(.nsList)

	Set key = $ORDER(nsList(""))
	While key '= "" {
		Do result.namespaces.%Push({"name": (key)})
		Set key = $ORDER(nsList(key))
	}

	Write result.%ToJSON()
	Quit $$$OK
}

/// List endpoint — returns available productions, DTLs, or BPLs in a given namespace
/// GET /list?type=production&namespace=IRISAPP
/// GET /list?type=dtl&namespace=IRISAPP
/// GET /list?type=bpl&namespace=IRISAPP
ClassMethod List() As %Status
{
	Set %response.ContentType = "application/json"
	Set listType = $ZCONVERT(%request.Get("type", "production"), "L")
	Set ns = %request.Get("namespace", $NAMESPACE)

	If listType = "production" {
		Write ##class(AppAgent.Tools.ProductionDocs).GetProductionList(ns).%ToJSON()
	} ElseIf listType = "dtl" {
		Write ##class(AppAgent.Tools.ProductionDocs).ListDataTransformations(ns).%ToJSON()
	} ElseIf listType = "bpl" {
		Write ##class(AppAgent.Tools.ProductionDocs).ListBusinessProcesses(ns).%ToJSON()
	} Else {
		Set %response.Status = "400 Bad Request"
		Write {"error": "Unknown type. Use production, dtl, or bpl"}.%ToJSON()
	}

	Quit $$$OK
}

/// Chat endpoint — send a message within a persistent session
/// 
/// Accepts a sessionId so the agent remembers prior conversation turns.
/// Omit sessionId on the first message — one is generated and returned.
/// Send it back on every subsequent message to maintain continuity.
/// 
/// Request body:  {"message": "...", "sessionId": "optional-existing-id"}
/// Response body: {"response": "...", "sessionId": "session-id-to-reuse"}
ClassMethod Chat() As %Status
{
	Set %response.ContentType = "application/json"
	Set %response.Timeout = 300

	Set body = ##class(%DynamicObject).%FromJSON(%request.Content)
	If body = "" {
		Set %response.Status = "400 Bad Request"
		Write {"error": "Request body is missing or not valid JSON"}.%ToJSON()
		Quit $$$OK
	}

	Set message = body.message
	If message = "" {
		Set %response.Status = "400 Bad Request"
		Write {"error": "Missing required field: message"}.%ToJSON()
		Quit $$$OK
	}

	// Use provided sessionId or generate a new one
	Set sessionId = body.%Get("sessionId")
	If sessionId = "" {
		Set guid = $SYSTEM.Util.CreateGUID()
		Set sessionId = $TRANSLATE(guid, "{}-", "")
	}

	// Pick up the namespace, type and component the user has selected in the UI
	Set chatNamespace = body.namespace
	If chatNamespace = "" Set chatNamespace = $NAMESPACE
	Set chatDocType = body.docType
	Set chatComponent = body.component

	// Load existing conversation history for this session
	Set historyJSON = $GET(^AppAgent.Sessions(sessionId))
	If historyJSON = "" Set historyJSON = "[]"
	Set historyArr = ##class(%Library.DynamicArray).%FromJSON(historyJSON)

	// Inject namespace, type and component context so the agent knows exactly what the user is looking at
	Set fullMessage = "Current user context in the UI:" _ $CHAR(10)
	Set fullMessage = fullMessage _ "- Namespace: " _ chatNamespace _ $CHAR(10)
	If chatDocType '= "" Set fullMessage = fullMessage _ "- Type: " _ chatDocType _ $CHAR(10)
	If chatComponent '= "" Set fullMessage = fullMessage _ "- Selected component: " _ chatComponent _ $CHAR(10)
	Set fullMessage = fullMessage _ "Use this context for all tool calls. When the user refers to 'this production', 'this component', 'the selected one' etc. use the values above." _ $CHAR(10)
	Set fullMessage = fullMessage _ "User message: " _ message
	If historyArr.%Size() > 0 {
		Set contextLines = "You are continuing a conversation. Here is the recent history:" _ $CHAR(10)
		Set startIdx = historyArr.%Size() - 6
		If startIdx < 0 Set startIdx = 0
		For i = startIdx:1:historyArr.%Size()-1 {
			Set msg = historyArr.%Get(i)
			Set contextLines = contextLines _ msg.role _ ": " _ msg.text _ $CHAR(10)
		}
		Set fullMessage = "Current user context in the UI:" _ $CHAR(10)
		Set fullMessage = fullMessage _ "- Namespace: " _ chatNamespace _ $CHAR(10)
		If chatDocType '= "" Set fullMessage = fullMessage _ "- Type: " _ chatDocType _ $CHAR(10)
		If chatComponent '= "" Set fullMessage = fullMessage _ "- Selected component: " _ chatComponent _ $CHAR(10)
		Set fullMessage = fullMessage _ "Use this context for all tool calls." _ $CHAR(10)
		Set fullMessage = fullMessage _ contextLines _ $CHAR(10) _ "Current message: " _ message
	}

	// Initialize the agent and get a response
	Set agent = ##class(AppAgent.Agent).%New()
	Set sc = agent.%Init()
	If $$$ISERR(sc) {
		Set %response.Status = "500 Internal Server Error"
		Set errMsg = $SYSTEM.Status.GetErrorText(sc)
		Write {"error": (errMsg)}.%ToJSON()
		Quit $$$OK
	}

	Set result = ""
	Try {
		Set session = agent.CreateSession()
		Set response = agent.Chat(session, fullMessage)

		// Append the new exchange to history
		Do historyArr.%Push({"role": "user", "text": (message)})
		Do historyArr.%Push({"role": "agent", "text": (response.Content)})

		// Persist history and timestamp
		Set ^AppAgent.Sessions(sessionId) = historyArr.%ToJSON()
		Set ^AppAgent.Sessions(sessionId, "lastUsed") = $HOROLOG

		Set result = {}
		Set result.response = response.Content
		Set result.sessionId = sessionId
	} Catch ex {
		Set %response.Status = "500 Internal Server Error"
		Set errMsg = ex.DisplayString()
		Set result = {"error": (errMsg)}
	}

	Do ..PurgeStaleSessions()
	Write result.%ToJSON()
	Quit $$$OK
}

/// Removes sessions from the global that have not been used in over 24 hours
ClassMethod PurgeStaleSessions() [ Private ]
{
	Set cutoff = $HOROLOG - 1
	Set sid = $ORDER(^AppAgent.Sessions(""))
	While sid '= "" {
		Set next = $ORDER(^AppAgent.Sessions(sid))
		If $GET(^AppAgent.Sessions(sid, "lastUsed"), 0) < cutoff {
			Kill ^AppAgent.Sessions(sid)
		}
		Set sid = next
	}
}

/// Document endpoint — generates and returns a downloadable documentation file
/// 
/// Request body:
///   {
///     "target":    "IRISAPPPKG.FoundationProduction",
///     "type":      "production",
///     "format":    "pdf",
///     "namespace": "IRISAPP"
///   }
ClassMethod Document() As %Status
{
	Set %response.Timeout = 300

	Set body = ##class(%DynamicObject).%FromJSON(%request.Content)
	If body = "" {
		Set %response.ContentType = "application/json"
		Set %response.Status = "400 Bad Request"
		Write {"error": "Request body is missing or not valid JSON"}.%ToJSON()
		Quit $$$OK
	}

	Set target = body.target
	Set docType = body.type
	If docType = "" Set docType = "production"
	Set docType = $ZCONVERT(docType, "L")
	Set fmt = body.format
	If fmt = "" Set fmt = "txt"
	Set fmt = $ZCONVERT(fmt, "L")
	Set ns = body.namespace
	If ns = "" Set ns = $NAMESPACE
	Set templateText = body.templateText
	If templateText = "" Set templateText = ""
	Set audience = body.audience
	If audience = "" Set audience = "developer"

	// Extract user feedback from the chat session if one exists
	Set userInstructions = ""
	Set docSessionId = body.%Get("sessionId")
	If docSessionId '= "" {
		Set historyJSON = $GET(^AppAgent.Sessions(docSessionId))
		If historyJSON '= "" {
			Set historyArr = ##class(%Library.DynamicArray).%FromJSON(historyJSON)
			For i = 0:1:historyArr.%Size()-1 {
				Set msg = historyArr.%Get(i)
				If msg.role = "user" {
					Set userInstructions = userInstructions _ msg.text _ $CHAR(10)
				}
			}
		}
	}

	If target = "" {
		Set %response.ContentType = "application/json"
		Set %response.Status = "400 Bad Request"
		Write {"error": "Missing required field: target"}.%ToJSON()
		Quit $$$OK
	}

	If fmt '= "txt" && (fmt '= "pdf") && (fmt '= "docx") {
		Set %response.ContentType = "application/json"
		Set %response.Status = "400 Bad Request"
		Write {"error": "Unsupported format. Use txt, pdf, or docx"}.%ToJSON()
		Quit $$$OK
	}

	// Generate documentation based on the type selected
	If docType = "production" {
		Set docResult = ##class(AppAgent.Tools.ProductionDocs).GenerateDocumentation(target, ns, templateText, audience, userInstructions)
	} ElseIf docType = "dtl" {
		Set docResult = ##class(AppAgent.Tools.ProductionDocs).GenerateComponentDocumentation(target, "DTL", ns, templateText, audience, userInstructions)
	} ElseIf docType = "bpl" {
		Set docResult = ##class(AppAgent.Tools.ProductionDocs).GenerateComponentDocumentation(target, "BPL", ns, templateText, audience, userInstructions)
	} Else {
		Set %response.ContentType = "application/json"
		Set %response.Status = "400 Bad Request"
		Write {"error": "Unknown type. Use production, dtl, or bpl"}.%ToJSON()
		Quit $$$OK
	}

	If docResult.%IsDefined("error") {
		Set %response.ContentType = "application/json"
		Set %response.Status = "500 Internal Server Error"
		Write docResult.%ToJSON()
		Quit $$$OK
	}

	Set docText = docResult.documentation

	// Write documentation to temp files — text goes to a file so shell
	// special characters (backticks, $, etc.) are never interpreted by the shell
	Set tmpDir = "/tmp/"
	Set fileName = $TRANSLATE(docType, "abcdefghijklmnopqrstuvwxyz", "ABCDEFGHIJKLMNOPQRSTUVWXYZ") _ "Docs_" _ $TRANSLATE(target, ".", "_") _ "." _ fmt
	Set filePath = tmpDir _ fileName
	Set textFile = tmpDir _ "doctext_" _ $JOB _ ".txt"

	Set textStream = ##class(%Stream.FileCharacter).%New()
	Set sc = textStream.LinkToFile(textFile)
	Do textStream.Write(docText)
	Do textStream.%Save()

	Set pyScript = "/home/irisowner/dev/src/AppAgent/docgen.py"
	Set cmd = "python3 """ _ pyScript _ """ " _ fmt _ " """ _ filePath _ """ """ _ textFile _ """"
	Set rc = $ZF(-1, cmd)

	If rc '= 0 {
		Set %response.ContentType = "application/json"
		Set %response.Status = "500 Internal Server Error"
		Write {"error": "Failed to generate document file"}.%ToJSON()
		Quit $$$OK
	}

	// Set content type and return the file as a download
	If fmt = "txt" {
		Set %response.ContentType = "text/plain"
	} ElseIf fmt = "pdf" {
		Set %response.ContentType = "application/pdf"
	} ElseIf fmt = "docx" {
		Set %response.ContentType = "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
	}

	Do %response.SetHeader("Content-Disposition", "attachment; filename=""" _ fileName _ """")

	Set stream = ##class(%Stream.FileBinary).%New()
	Set sc = stream.LinkToFile(filePath)
	If $$$ISERR(sc) {
		Set %response.ContentType = "application/json"
		Set %response.Status = "500 Internal Server Error"
		Write {"error": "Failed to read generated file"}.%ToJSON()
		Quit $$$OK
	}

	While 'stream.AtEnd {
		Write stream.Read(32768)
	}

	Quit $$$OK
}

/// Preview endpoint — returns a structured outline of what the documentation will contain
/// without generating the full document. Fast and cheap — gives the user a chance to
/// review the projected structure before committing to a full download.
/// 
/// Request body: {"target": "...", "type": "production", "namespace": "IRISAPP"}
/// Response:     {"target": "...", "type": "...", "outline": {...}}
ClassMethod Preview() As %Status
{
	Set %response.ContentType = "application/json"
	Set %response.Timeout = 120

	Set body = ##class(%DynamicObject).%FromJSON(%request.Content)
	If body = "" {
		Set %response.Status = "400 Bad Request"
		Write {"error": "Request body is missing or not valid JSON"}.%ToJSON()
		Quit $$$OK
	}

	Set target = body.target
	Set docType = body.type
	If docType = "" Set docType = "production"
	Set docType = $ZCONVERT(docType, "L")
	Set ns = body.namespace
	If ns = "" Set ns = $NAMESPACE

	If target = "" {
		Set %response.Status = "400 Bad Request"
		Write {"error": "Missing required field: target"}.%ToJSON()
		Quit $$$OK
	}

	Set result = ##class(AppAgent.Tools.ProductionDocs).GeneratePreview(target, docType, ns)
	Write result.%ToJSON()
	Quit $$$OK
}

/// Upload template endpoint — accepts a file upload, extracts the text content,
/// and returns it so the React app can pass it to the document generation request.
/// Supports .txt, .docx, and .pdf files.
ClassMethod UploadTemplate() As %Status
{
	Set %response.ContentType = "application/json"

	Set mimeData = %request.GetMimeData("file")
	If mimeData = "" {
		Set %response.Status = "400 Bad Request"
		Write {"error": "No file uploaded. Send the file as multipart form data with field name 'file'."}.%ToJSON()
		Quit $$$OK
	}

	Set fileName = mimeData.FileName
	Set ext = $ZCONVERT($PIECE(fileName, ".", $LENGTH(fileName, ".")), "L")

	If ext '= "txt" && (ext '= "docx") && (ext '= "pdf") {
		Set %response.Status = "400 Bad Request"
		Write {"error": "Unsupported file type. Upload a .txt, .docx, or .pdf file."}.%ToJSON()
		Quit $$$OK
	}

	// Save uploaded file to temp location
	Set tmpInput = "/tmp/template_upload_" _ $JOB _ "." _ ext
	Set tmpOutput = "/tmp/template_text_" _ $JOB _ ".txt"

	Set fileStream = ##class(%Stream.FileBinary).%New()
	Set sc = fileStream.LinkToFile(tmpInput)
	Do fileStream.CopyFromAndSave(mimeData)

	// Extract text using Python
	Set pyScript = "/home/irisowner/dev/src/AppAgent/extract_text.py"
	Set cmd = "python3 """ _ pyScript _ """ """ _ tmpInput _ """ """ _ tmpOutput _ """"
	Set rc = $ZF(-1, cmd)

	If rc '= 0 {
		Set %response.Status = "500 Internal Server Error"
		Write {"error": "Failed to extract text from the uploaded file."}.%ToJSON()
		Quit $$$OK
	}

	// Read the extracted text
	Set textStream = ##class(%Stream.FileCharacter).%New()
	Set sc = textStream.LinkToFile(tmpOutput)
	Set extractedText = ""
	While 'textStream.AtEnd {
		Set extractedText = extractedText _ textStream.Read(32000)
	}

	// Trim to a reasonable length to avoid oversized prompts
	If $LENGTH(extractedText) > 8000 {
		Set extractedText = $EXTRACT(extractedText, 1, 8000) _ "..."
	}

	Write {"templateText": (extractedText), "fileName": (fileName)}.%ToJSON()
	Quit $$$OK
}

}
