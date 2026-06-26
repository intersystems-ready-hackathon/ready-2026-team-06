Include (%AI, %occStatus)

/// Tool for generating AI-powered documentation from IRIS Interoperability Production configurations.
/// 
/// An IRIS Interoperability Production is a container for integration components — Business Services
/// that receive data, Business Processes that route and transform it, and Business Operations that
/// send it to destinations. This tool reads that configuration directly from IRIS and uses an LLM
/// to produce human-readable documentation explaining not just what each component is, but why it
/// exists and what role it plays in the overall data flow.
/// 
/// Methods progress from narrow to broad:
///   GetProductionList      — discover what productions exist
///   GetProductionComponents — see what components are inside one
///   GetComponentSettings   — inspect the configuration of one component
///   GetProductionSummary   — pull everything together into one structured object
///   GenerateDocumentation  — pass that structure to an LLM and get back plain-English docs
Class AppAgent.Tools.ProductionDocs Extends %AI.Tool
{

/// List all Interoperability Productions available in the current IRIS namespace
/// 
/// This is the starting point. Before documenting anything the agent needs to know what
/// productions exist. Each production represents a complete integration application —
/// for example an ADT feed, a lab results pipeline, or an order management workflow.
/// Returns a list of production names the agent can then pass to other methods.
ClassMethod GetProductionList(Namespace As %String = "") As %DynamicObject
{
	Set result = {"productions": []}

	New $NAMESPACE
	If Namespace '= "" Set $NAMESPACE = Namespace

	Set stmt = ##class(%SQL.Statement).%New()
	Set sc = stmt.%Prepare("SELECT %ID As Name FROM Ens_Config.Production")
	If $$$ISERR(sc) Quit {"error": ($SYSTEM.Status.GetErrorText(sc))}

	Set rs = stmt.%Execute()
	While rs.%Next() {
		Do result.productions.%Push({"name": (rs.%Get("Name"))})
	}

	If result.productions.%Size() = 0 {
		Quit {"error": "No productions found in this namespace."}
	}

	Quit result
}

/// Get all components of a named production — Business Services, Business Processes and Business Operations
/// 
/// A production is made up of individual components each responsible for one part of the integration.
/// Business Services receive incoming data (e.g. an HL7 listener on a TCP port).
/// Business Processes contain the routing and transformation logic.
/// Business Operations send data out to external systems (e.g. a REST or SOAP call).
/// This method returns every component with its class name, category, enabled status and any
/// developer comment — giving the agent the raw material to understand what is in the production.
ClassMethod GetProductionComponents(ProductionName As %String(DESCRIPTION="The full name of the production e.g. DOCAIPKG.FoundationProduction"), Namespace As %String(DESCRIPTION="The IRIS namespace the production lives in e.g. DOCAI or IRISAPP. Always pass this when the user is working in a specific namespace.") = "") As %DynamicObject
{
	New $NAMESPACE
	If Namespace '= "" Set $NAMESPACE = Namespace
	Set prod = ##class(Ens.Config.Production).%OpenId(ProductionName)
	If prod = "" {
		Set err = "Production '" _ ProductionName _ "' not found. Use GetProductionList to see available productions."
		Quit {"error": (err)}
	}

	Set result = {"production": (ProductionName), "components": []}

	For i = 1:1:prod.Items.Count() {
		Set item = prod.Items.GetAt(i)
		Do result.components.%Push({
			"name": (item.Name),
			"className": (item.ClassName),
			"category": (item.Category),
			"enabled": (item.Enabled),
			"comment": (item.Comment),
			"poolSize": (item.PoolSize)
		})
	}

	Quit result
}

/// Get the configuration settings for a specific component within a production
/// 
/// Every component in a production has settings that control exactly how it behaves —
/// things like which port it listens on, which URL it calls, how many messages it processes
/// at once, timeouts, credentials references, and message format options.
/// These settings are critical for understanding WHY a component is configured the way it is
/// and what it is actually connecting to. This method returns all settings for one component
/// so the agent can include that detail in its documentation.
ClassMethod GetComponentSettings(ProductionName As %String(DESCRIPTION="The full name of the production"), ComponentName As %String(DESCRIPTION="The exact name of the component within the production"), Namespace As %String(DESCRIPTION="The IRIS namespace e.g. DOCAI or IRISAPP") = "") As %DynamicObject
{
	New $NAMESPACE
	If Namespace '= "" Set $NAMESPACE = Namespace
	Set prod = ##class(Ens.Config.Production).%OpenId(ProductionName)
	If prod = "" {
		Set err = "Production '" _ ProductionName _ "' not found."
		Quit {"error": (err)}
	}

	Set result = {"component": (ComponentName), "settings": []}
	Set found = 0

	For i = 1:1:prod.Items.Count() {
		Set item = prod.Items.GetAt(i)
		If item.Name '= ComponentName Continue

		Set found = 1
		For j = 1:1:item.Settings.Count() {
			Set setting = item.Settings.GetAt(j)
			Do result.settings.%Push({
				"name": (setting.Name),
				"value": (setting.Value),
				"target": (setting.Target)
			})
		}
		Quit
	}

	If 'found {
		Set err = "Component '" _ ComponentName _ "' not found in production '" _ ProductionName _ "'."
		Quit {"error": (err)}
	}

	Quit result
}

/// Build a complete structured summary of a production including all components and all their settings
/// 
/// This method is the aggregator. Rather than calling GetProductionComponents and GetComponentSettings
/// separately for every component, this pulls everything together in a single call — every component
/// with every setting nested inside it. The result is a complete picture of the entire production
/// configuration in one structured JSON object. This is what gets passed to GenerateDocumentation
/// so the LLM has full context before writing anything.
ClassMethod GetProductionSummary(ProductionName As %String(DESCRIPTION="The full name of the production to summarize"), Namespace As %String = "") As %DynamicObject
{
	New $NAMESPACE
	If Namespace '= "" Set $NAMESPACE = Namespace
	Set prod = ##class(Ens.Config.Production).%OpenId(ProductionName)
	If prod = "" {
		Set err = "Production '" _ ProductionName _ "' not found. Use GetProductionList to see available productions."
		Quit {"error": (err)}
	}

	Set result = {
		"production": (ProductionName),
		"description": (prod.Description),
		"components": []
	}

	// Try the runtime Items collection first
	For i = 1:1:prod.Items.Count() {
		Set item = prod.Items.GetAt(i)
		Set component = {
			"name": (item.Name),
			"className": (item.ClassName),
			"category": (item.Category),
			"enabled": (item.Enabled),
			"comment": (item.Comment),
			"poolSize": (item.PoolSize),
			"settings": []
		}
		For j = 1:1:item.Settings.Count() {
			Set setting = item.Settings.GetAt(j)
			Do component.settings.%Push({
				"name": (setting.Name),
				"value": (setting.Value),
				"target": (setting.Target)
			})
		}
		Do result.components.%Push(component)
	}

	// If no components found in runtime config, fall back to reading from the class XData definition.
	// This handles productions that are defined in code but have not yet been started,
	// which means their config has not been written to runtime globals yet.
	If result.components.%Size() = 0 {
		Set xdata = ##class(%Dictionary.XDataDefinition).%OpenId(ProductionName _ "||ProductionDefinition")
		If xdata '= "" {
			Set xmlStr = ""
			While 'xdata.Data.AtEnd {
				Set xmlStr = xmlStr _ xdata.Data.Read(32000)
			}
			Set reader = ##class(%XML.Reader).%New()
			Set sc = reader.OpenString(xmlStr)
			If $$$ISOK(sc) {
				Do reader.Correlate("Item", "Ens.Config.Item")
				While reader.Next(.item, .sc) {
					Set component = {
						"name": (item.Name),
						"className": (item.ClassName),
						"category": (item.Category),
						"enabled": (item.Enabled),
						"comment": (item.Comment),
						"poolSize": (item.PoolSize),
						"settings": [],
						"source": "class-definition"
					}
					For j = 1:1:item.Settings.Count() {
						Set setting = item.Settings.GetAt(j)
						Do component.settings.%Push({
							"name": (setting.Name),
							"value": (setting.Value),
							"target": (setting.Target)
						})
					}
					Do result.components.%Push(component)
				}
			}
		}
	}

	// For each routing engine, find its business rule and extract any referenced DTL transforms.
	// This gives the LLM visibility into the actual field-level mapping logic that lives
	// inside the rules — not just the fact that a rule exists.
	Set referencedTransforms = []
	Set seenDTLs = ""
	For i = 1:1:result.components.%Size() {
		Set comp = result.components.%Get(i-1)
		If $FIND(comp.className, "RoutingEngine") > 0 || $FIND(comp.className, "MsgRouter") > 0 {
			For j = 1:1:comp.settings.%Size() {
				Set s = comp.settings.%Get(j-1)
				If s.name = "BusinessRuleName" && (s.value '= "") {
					Set dtlNames = ..ExtractDTLsFromRule(s.value)
					For k = 1:1:dtlNames.%Size() {
						Set dtlName = dtlNames.%Get(k-1)
						If dtlName '= "" && ($FIND(seenDTLs, "|" _ dtlName _ "|") = 0) {
							Set seenDTLs = seenDTLs _ "|" _ dtlName _ "|"
							Set dtlInfo = ..GetDTLSource(dtlName)
							If 'dtlInfo.%IsDefined("error") {
								Do referencedTransforms.%Push(dtlInfo)
							}
						}
					}
				}
			}
		}
	}
	If referencedTransforms.%Size() > 0 {
		Do result.%Set("referencedTransforms", referencedTransforms)
	}

	Quit result
}

/// Extracts all DTL class names referenced as transform targets in an IRIS business rule XData block.
/// Parses the RuleDefinition XML looking for transform="ClassName" attributes.
ClassMethod ExtractDTLsFromRule(RuleClassName As %String) As %DynamicArray [ Private ]
{
	Set dtls = []
	Set xdata = ##class(%Dictionary.XDataDefinition).%OpenId(RuleClassName _ "||RuleDefinition")
	If xdata = "" Quit dtls

	Set xml = ""
	While 'xdata.Data.AtEnd {
		Set xml = xml _ xdata.Data.Read(32000)
	}

	// Parse transform="ClassName" attributes from the rule XML
	Set searchStr = "transform="
	Set pos = 1
	For {
		Set found = $FIND(xml, searchStr, pos)
		If found = 0 Quit
		Set quoteChar = $EXTRACT(xml, found)
		Set closePos = $FIND(xml, quoteChar, found + 1)
		If closePos = 0 Quit
		Set dtlName = $EXTRACT(xml, found + 1, closePos - 2)
		If dtlName '= "" {
			Do dtls.%Push(dtlName)
		}
		Set pos = closePos
	}
	Quit dtls
}

/// Analyzes a template document and produces a detailed structural blueprint
/// describing the exact format, hierarchy, content patterns, and tone of each section.
/// This blueprint is then used as precise formatting instructions for document generation
/// instead of asking the LLM to loosely eyeball the raw template text.
ClassMethod AnalyzeTemplate(TemplateText As %String) As %String [ Private ]
{
	Set apiKey = $SYSTEM.Util.GetEnviron("OPENAI_API_KEY")
	If apiKey = "" Quit TemplateText

	Set prompt = "You are a document structure analyst. Analyze the following document and produce a detailed structural blueprint." _ $CHAR(10)
	Set prompt = prompt _ "For EACH section in the document, describe:" _ $CHAR(10)
	Set prompt = prompt _ "1. The exact heading text and its level (H1, H2, H3, H4)" _ $CHAR(10)
	Set prompt = prompt _ "2. The content format used within that section: bullet points, numbered lists, paragraphs, tables, or a mix" _ $CHAR(10)
	Set prompt = prompt _ "3. The approximate length and level of detail (brief one-liner, short paragraph, detailed multi-paragraph)" _ $CHAR(10)
	Set prompt = prompt _ "4. Whether sub-items use bold labels (e.g. Type:, Purpose:) followed by descriptions" _ $CHAR(10)
	Set prompt = prompt _ "5. Any specific patterns like: numbered steps, question-and-answer format, requirement lists, process flows" _ $CHAR(10)
	Set prompt = prompt _ "6. The overall tone: formal, conversational, technical, executive" _ $CHAR(10) _ $CHAR(10)
	Set prompt = prompt _ "Output the blueprint as a structured list that another writer could follow exactly to produce a document with identical formatting." _ $CHAR(10)
	Set prompt = prompt _ "Use markdown heading syntax (# ## ###) in your blueprint to show the heading levels." _ $CHAR(10) _ $CHAR(10)
	Set prompt = prompt _ "Document to analyze:" _ $CHAR(10) _ TemplateText

	Set blueprint = ""
	Try {
		Set provider = ##class(%AI.Provider).Create("openai", {"api_key": (apiKey)})
		Set agent = ##class(%AI.Agent).%New(provider)
		Set agent.Model = "gpt-4o"
		Set agent.SystemPrompt = "You are a document structure analyst. Output only the structural blueprint, no commentary."
		Set session = agent.CreateSession()
		Set response = agent.Chat(session, prompt)
		Set blueprint = response.Content
	} Catch ex {
		Set blueprint = TemplateText
	}

	If blueprint = "" Set blueprint = TemplateText
	Quit blueprint
}

/// Find all DTL Data Transformations referenced inside the business rules of a production
/// 
/// Productions often invoke DTLs from within routing engine business rules using
/// transform actions. These DTLs do not appear as production components — they are
/// hidden inside the rule logic. This method finds them by reading the business rule
/// XData of any routing engine component and extracting all transform class references.
/// Use this when a user asks whether a production uses any DTLs or transformations.
ClassMethod GetProductionDTLs(ProductionName As %String(DESCRIPTION="The full name of the production to inspect for DTL references"), Namespace As %String(DESCRIPTION="The IRIS namespace e.g. DOCAI") = "") As %DynamicObject
{
	New $NAMESPACE
	If Namespace '= "" {
		Set $NAMESPACE = Namespace
	}

	Set prod = ##class(Ens.Config.Production).%OpenId(ProductionName)
	If prod = "" {
		Set err = "Production '" _ ProductionName _ "' not found."
		Quit {"error": (err)}
	}

	Set result = {"production": (ProductionName), "referencedDTLs": []}
	Set seenDTLs = ""

	For i = 1:1:prod.Items.Count() {
		Set item = prod.Items.GetAt(i)
		If $FIND(item.ClassName, "RoutingEngine") > 0 || $FIND(item.ClassName, "MsgRouter") > 0 {
			For j = 1:1:item.Settings.Count() {
				Set setting = item.Settings.GetAt(j)
				If setting.Name = "BusinessRuleName" && (setting.Value '= "") {
					Set dtlNames = ..ExtractDTLsFromRule(setting.Value)
					For k = 1:1:dtlNames.%Size() {
						Set dtlName = dtlNames.%Get(k-1)
						If dtlName '= "" && ($FIND(seenDTLs, "|" _ dtlName _ "|") = 0) {
							Set seenDTLs = seenDTLs _ "|" _ dtlName _ "|"
							Do result.referencedDTLs.%Push({
								"dtlClass": (dtlName),
								"referencedInRule": (setting.Value),
								"referencingComponent": (item.Name)
							})
						}
					}
				}
			}
		}
	}

	If result.referencedDTLs.%Size() = 0 {
		Set result.summary = "No DTL transforms were found referenced in the business rules of this production."
	} Else {
		Set result.summary = "Found " _ result.referencedDTLs.%Size() _ " DTL(s) referenced in the production business rules."
	}

	Quit result
}

/// List all Data Transformation (DTL) classes in the current namespace
/// 
/// DTLs are the mapping classes in IRIS that transform one message format into another.
/// For example an HL7 ADT message being mapped to a FHIR Patient resource.
/// Returns a list of class names the agent or UI can use to select one for documentation.
ClassMethod ListDataTransformations(Namespace As %String = "") As %DynamicObject
{
	Set result = {"transformations": []}

	New $NAMESPACE
	If Namespace '= "" Set $NAMESPACE = Namespace

	Set stmt = ##class(%SQL.Statement).%New()
	Set sc = stmt.%Prepare("SELECT Name FROM %Dictionary.ClassDefinition WHERE Super LIKE '%Ens.DataTransformDTL%' ORDER BY Name")
	If $$$ISERR(sc) Quit {"error": ($SYSTEM.Status.GetErrorText(sc))}

	Set rs = stmt.%Execute()
	While rs.%Next() {
		Do result.transformations.%Push({"name": (rs.%Get("Name"))})
	}

	If result.transformations.%Size() = 0 {
		Quit {"error": "No Data Transformations found in this namespace."}
	}

	Quit result
}

/// List all Business Process (BPL) classes in the current namespace
/// 
/// BPLs are the orchestration classes in IRIS that define workflow logic —
/// routing messages, making decisions, calling services, and handling errors.
/// Returns a list of class names the agent or UI can use to select one for documentation.
ClassMethod ListBusinessProcesses(Namespace As %String = "") As %DynamicObject
{
	Set result = {"processes": []}

	New $NAMESPACE
	If Namespace '= "" Set $NAMESPACE = Namespace

	Set stmt = ##class(%SQL.Statement).%New()
	Set sc = stmt.%Prepare("SELECT Name FROM %Dictionary.ClassDefinition WHERE Super LIKE '%Ens.BusinessProcessBPL%' ORDER BY Name")
	If $$$ISERR(sc) Quit {"error": ($SYSTEM.Status.GetErrorText(sc))}

	Set rs = stmt.%Execute()
	While rs.%Next() {
		Do result.processes.%Push({"name": (rs.%Get("Name"))})
	}

	If result.processes.%Size() = 0 {
		Quit {"error": "No Business Processes found in this namespace."}
	}

	Quit result
}

/// Retrieve the XML source definition of a specific Data Transformation class
/// 
/// Every DTL in IRIS stores its mapping logic as XML inside an XData block.
/// This method reads that XML so the LLM can understand exactly what fields
/// are being mapped, transformed, or conditionally set.
ClassMethod GetDTLSource(ClassName As %String(DESCRIPTION="The full class name of the DTL e.g. MyApp.Transforms.ADTtoFHIR"), Namespace As %String(DESCRIPTION="The IRIS namespace where the DTL lives e.g. DOCAI. Always pass this when working in a specific namespace.") = "") As %DynamicObject
{
	New $NAMESPACE
	If Namespace '= "" {
		Set $NAMESPACE = Namespace
	} ElseIf $PIECE(ClassName, ".", 1) '= "" {
		Set $NAMESPACE = $PIECE(ClassName, ".", 1)
	}
	Set xdata = ##class(%Dictionary.XDataDefinition).%OpenId(ClassName _ "||DTL")
	If xdata = "" {
		Set err = "DTL '" _ ClassName _ "' not found in this namespace."
		Quit {"error": (err)}
	}

	Set source = ""
	Set stream = xdata.Data
	While 'stream.AtEnd {
		Set source = source _ stream.Read(32000)
	}

	Quit {"className": (ClassName), "type": "DTL", "source": (source)}
}

/// Retrieve the XML source definition of a specific Business Process class
/// 
/// Every BPL in IRIS stores its workflow logic as XML inside an XData block.
/// This method reads that XML so the LLM can understand the process flow,
/// decision points, activities, and routing logic.
ClassMethod GetBPLSource(ClassName As %String(DESCRIPTION="The full class name of the BPL e.g. MyApp.Processes.PatientRouter"), Namespace As %String(DESCRIPTION="The IRIS namespace where the BPL lives e.g. DOCAI. Always pass this when working in a specific namespace.") = "") As %DynamicObject
{
	New $NAMESPACE
	If Namespace '= "" {
		Set $NAMESPACE = Namespace
	} ElseIf $PIECE(ClassName, ".", 1) '= "" {
		Set $NAMESPACE = $PIECE(ClassName, ".", 1)
	}
	Set xdata = ##class(%Dictionary.XDataDefinition).%OpenId(ClassName _ "||BPL")
	If xdata = "" {
		Set err = "BPL '" _ ClassName _ "' not found in this namespace."
		Quit {"error": (err)}
	}

	Set source = ""
	Set stream = xdata.Data
	While 'stream.AtEnd {
		Set source = source _ stream.Read(32000)
	}

	Quit {"className": (ClassName), "type": "BPL", "source": (source)}
}

/// Generate comprehensive plain-English documentation for a DTL or BPL class
/// 
/// Reads the XML source of the specified component and passes it to the LLM
/// with tailored instructions based on the component type.
/// 
/// For DTL: explains the source and target types, each field mapping, and any
/// conditional logic or transformations applied to the data.
/// 
/// For BPL: explains the workflow purpose, each step and decision point,
/// routing logic, error handling, and what the process orchestrates.
ClassMethod GenerateComponentDocumentation(ClassName As %String(DESCRIPTION="The full class name of the DTL or BPL to document"), ComponentType As %String(DESCRIPTION="The type of component: DTL or BPL"), Namespace As %String = "", TemplateText As %String = "", Audience As %String = "developer", UserInstructions As %String = "") As %DynamicObject
{
	New $NAMESPACE
	If Namespace '= "" Set $NAMESPACE = Namespace

	// Build audience-specific instructions
	Set audienceInstructions = ""
	If Audience = "developer" {
		Set audienceInstructions = "The audience is a developer. Include full technical detail: exact field paths, conditional logic, and transformation rules."
	} ElseIf Audience = "architect" {
		Set audienceInstructions = "The audience is an architect. Focus on what data structures are being mapped and why, design decisions, and integration patterns."
	} ElseIf Audience = "project_manager" {
		Set audienceInstructions = "The audience is a project manager with no technical background. Start with a single plain-English executive summary sentence. Then explain in plain business terms: what this component does, why it exists, and what breaks if it is removed. Do NOT include class names, HL7 segment names, field paths, or any technical notation."
	} ElseIf Audience = "clinical" {
		Set audienceInstructions = "The audience is a clinical stakeholder. Start with a one-sentence patient care summary. Explain which patient data is involved and what clinical workflows depend on this component. Use clinical terminology. No technical details."
	}

	Set compType = $ZCONVERT($GET(ComponentType), "U")

	// Step 1 — Get the source XML
	If compType = "DTL" {
		Set sourceResult = ..GetDTLSource(ClassName)
	} ElseIf compType = "BPL" {
		Set sourceResult = ..GetBPLSource(ClassName)
	} Else {
		Quit {"error": "Unknown component type. Use DTL or BPL."}
	}

	If sourceResult.%IsDefined("error") Quit sourceResult

	Set source = sourceResult.source

	// Step 2 — Build a tailored prompt based on the component type
	Set prompt = "You are a technical documentation specialist for healthcare integration systems built on InterSystems IRIS." _ $CHAR(10)

	If compType = "DTL" {
		Set prompt = prompt _ "I am providing you with the XML source of an IRIS Data Transformation (DTL)." _ $CHAR(10)
		Set prompt = prompt _ "Please generate comprehensive documentation that covers:" _ $CHAR(10)
		Set prompt = prompt _ "1. The overall purpose of this transformation — what does it do at a high level?" _ $CHAR(10)
		Set prompt = prompt _ "2. The source and target message types — what data structures are being mapped?" _ $CHAR(10)
		Set prompt = prompt _ "3. Each significant field mapping — what is being mapped from where to where, and why?" _ $CHAR(10)
		Set prompt = prompt _ "4. Any conditional logic or data transformations applied." _ $CHAR(10)
		Set prompt = prompt _ "5. What would break if this transformation were removed or misconfigured." _ $CHAR(10)
	} ElseIf compType = "BPL" {
		Set prompt = prompt _ "I am providing you with the XML source of an IRIS Business Process (BPL)." _ $CHAR(10)
		Set prompt = prompt _ "Please generate comprehensive documentation that covers:" _ $CHAR(10)
		Set prompt = prompt _ "1. The overall purpose of this process — what workflow does it orchestrate?" _ $CHAR(10)
		Set prompt = prompt _ "2. The flow of the process — what are the steps, decisions, and branches?" _ $CHAR(10)
		Set prompt = prompt _ "3. Each activity — what it does and why it exists in the flow." _ $CHAR(10)
		Set prompt = prompt _ "4. Any conditional logic, error handling, or routing decisions." _ $CHAR(10)
		Set prompt = prompt _ "5. What would break if this process were removed or misconfigured." _ $CHAR(10)
	}

	If audienceInstructions '= "" {
		Set prompt = prompt _ "IMPORTANT AUDIENCE INSTRUCTION: " _ audienceInstructions _ $CHAR(10)
	}
	If TemplateText '= "" {
		Set blueprint = ..AnalyzeTemplate(TemplateText)
		Set prompt = prompt _ "IMPORTANT: The user has provided a template document. An analysis of its exact structure is below." _ $CHAR(10)
		Set prompt = prompt _ "Follow this structural blueprint precisely — match every heading level, content format, and style." _ $CHAR(10)
		Set prompt = prompt _ "ALWAYS use markdown heading syntax (# ## ###) for section titles." _ $CHAR(10)
		Set prompt = prompt _ "STRUCTURAL BLUEPRINT TO FOLLOW:" _ $CHAR(10) _ blueprint _ $CHAR(10) _ $CHAR(10)
	}
	Set prompt = prompt _ "Write in clear plain English suitable for both technical and non-technical readers." _ $CHAR(10)
	If UserInstructions '= "" {
		Set prompt = prompt _ $CHAR(10) _ "IMPORTANT: The user had a conversation before generating this document. Here are their messages — follow any guidance they provided about how the documentation should be written:" _ $CHAR(10)
		Set prompt = prompt _ UserInstructions _ $CHAR(10)
	}
	Set prompt = prompt _ "Here is the " _ compType _ " source: " _ $CHAR(10) _ source

	// Step 3 — Verify API key
	Set apiKey = $SYSTEM.Util.GetEnviron("OPENAI_API_KEY")
	If apiKey = "" {
		Quit {"error": "OPENAI_API_KEY is not set."}
	}

	// Step 4 — Call the LLM
	Set result = ""
	Try {
		Set provider = ##class(%AI.Provider).Create("openai", {"api_key": (apiKey)})
		Set agent = ##class(%AI.Agent).%New(provider)
		Set agent.Model = "gpt-4o"
		Set agent.SystemPrompt = "You are a technical documentation specialist for healthcare integration systems built on InterSystems IRIS."
		Set session = agent.CreateSession()
		Set response = agent.Chat(session, prompt)
		Set result = {"className": (ClassName), "type": (compType), "documentation": (response.Content)}
	} Catch ex {
		Set result = {"error": (ex.DisplayString())}
	}
	Quit result
}

/// Generate a lightweight preview outline of what the documentation will contain
/// 
/// This is a fast, cheap call compared to GenerateDocumentation or GenerateComponentDocumentation.
/// Instead of writing the full document, the LLM returns a structured JSON outline showing
/// the document title, a one-paragraph summary, and a list of sections with brief descriptions.
/// The user can review this before committing to a full document generation.
/// 
/// Accepts type: production, dtl, or bpl
ClassMethod GeneratePreview(Target As %String, DocType As %String, Namespace As %String = "") As %DynamicObject
{
	New $NAMESPACE
	If Namespace '= "" Set $NAMESPACE = Namespace

	Set docType = $ZCONVERT(DocType, "L")

	// Step 1 — Gather a lightweight summary of the target
	If docType = "production" {
		Set info = ..GetProductionSummary(Target)
		If info.%IsDefined("error") Quit info
		Set context = "Production: " _ Target _ $CHAR(10) _ info.%ToJSON()
	} ElseIf docType = "dtl" {
		Set info = ..GetDTLSource(Target)
		If info.%IsDefined("error") Quit info
		Set context = "DTL Class: " _ Target _ $CHAR(10) _ info.source
	} ElseIf docType = "bpl" {
		Set info = ..GetBPLSource(Target)
		If info.%IsDefined("error") Quit info
		Set context = "BPL Class: " _ Target _ $CHAR(10) _ info.source
	} Else {
		Quit {"error": "Unknown type. Use production, dtl, or bpl."}
	}

	// Step 2 — Build the preview prompt
	Set prompt = "You are a documentation specialist for IRIS healthcare integration systems." _ $CHAR(10)
	Set prompt = prompt _ "Based on the following IRIS configuration, generate a JSON document outline." _ $CHAR(10)
	Set prompt = prompt _ "Return ONLY valid JSON in this exact format — no markdown, no extra text:" _ $CHAR(10)
	Set prompt = prompt _ "{" _ $CHAR(10)
	Set prompt = prompt _ "  ""title"": ""Document title here""," _ $CHAR(10)
	Set prompt = prompt _ "  ""summary"": ""One paragraph overview of what this component does""," _ $CHAR(10)
	Set prompt = prompt _ "  ""sections"": [" _ $CHAR(10)
	Set prompt = prompt _ "    {""heading"": ""Section name"", ""description"": ""What this section will cover""}" _ $CHAR(10)
	Set prompt = prompt _ "  ]," _ $CHAR(10)
	Set prompt = prompt _ "  ""estimatedPages"": 3" _ $CHAR(10)
	Set prompt = prompt _ "}" _ $CHAR(10)
	Set prompt = prompt _ "Here is the configuration: " _ $CHAR(10) _ context

	// Step 3 — Verify API key
	Set apiKey = $SYSTEM.Util.GetEnviron("OPENAI_API_KEY")
	If apiKey = "" Quit {"error": "OPENAI_API_KEY is not set."}

	// Step 4 — Call the LLM and parse the outline
	Set result = ""
	Try {
		Set provider = ##class(%AI.Provider).Create("openai", {"api_key": (apiKey)})
		Set agent = ##class(%AI.Agent).%New(provider)
		Set agent.Model = "gpt-4o"
		Set agent.SystemPrompt = "You are a documentation specialist. Always respond with valid JSON only."
		Set session = agent.CreateSession()
		Set response = agent.Chat(session, prompt)
		Set content = response.Content
		// Strip markdown code fences if present
		Set content = $REPLACE(content, "```json", "")
		Set content = $REPLACE(content, "```", "")
		Set outline = ##class(%Library.DynamicObject).%FromJSON($ZSTRIP(content, "<>W"))
		Set result = {}
		Set result.target = Target
		Set result.type = DocType
		Do result.%Set("outline", outline)
	} Catch ex {
		Set result = {"error": (ex.DisplayString())}
	}
	Quit result
}

/// Generate comprehensive plain-English documentation for an entire IRIS Interoperability Production
/// 
/// This is the primary method the agent will call when a user asks to document a production.
/// It works in four steps:
/// 
/// Step 1 — Calls GetProductionSummary internally to retrieve the full production configuration
///           including every component and every setting.
/// 
/// Step 2 — Constructs a detailed prompt instructing the LLM to act as a healthcare integration
///           documentation specialist and explain the production in full.
/// 
/// Step 3 — Passes the configuration and prompt to the LLM (requires OPENAI_API_KEY in .env).
/// 
/// Step 4 — Returns the generated documentation as a string the agent can present to the user.
/// 
/// The output covers: overall production purpose, each component explained in plain English,
/// why each component exists, the data flow from start to finish, key settings explained,
/// and the impact of removing any component.
ClassMethod GenerateDocumentation(ProductionName As %String(DESCRIPTION="The full name of the production to document"), Namespace As %String = "", TemplateText As %String = "", Audience As %String = "developer", UserInstructions As %String = "") As %DynamicObject
{
	New $NAMESPACE
	If Namespace '= "" Set $NAMESPACE = Namespace

	// Step 1 — Gather the complete production configuration
	Set summary = ..GetProductionSummary(ProductionName)
	If summary.%IsDefined("error") Quit summary

	// Step 2 — Build audience-specific instructions
	Set audienceInstructions = ""
	If Audience = "developer" {
		Set audienceInstructions = "The audience is a software developer. Include full technical detail: exact class names, configuration setting names and values, field-level mappings, and any conditional logic. Use technical terminology freely."
	} ElseIf Audience = "architect" {
		Set audienceInstructions = "The audience is a solutions architect. Focus on design decisions, component interactions, data flow patterns, and integration architecture. Include class names but explain their architectural role. Balance technical depth with design rationale."
	} ElseIf Audience = "project_manager" {
		Set audienceInstructions = "The audience is a project manager with no technical background. Structure the document as follows: start with a single plain-English executive summary sentence that explains what this does in one line. Then cover: what business problem it solves, what it does in plain terms, business risks if it fails or is removed, and any dependencies or stakeholders who rely on it. Do NOT include any of the following: class names, HL7 version numbers, segment names (MSH, EVN, PID etc.), field path notation, configuration setting names or values, or any technical terminology. Write as if explaining to someone who has never used software integration tools."
	} ElseIf Audience = "clinical" {
		Set audienceInstructions = "The audience is a clinical stakeholder such as a physician, nurse, or clinical informaticist. Start with a one-sentence plain-English summary of what this does for patient care. Focus on: what patient data is being exchanged or transformed, which clinical workflows are supported or impacted, and what happens to patient care if this fails. Use clinical terminology where appropriate. Do NOT include technical class names, configuration values, or HL7 field path notation."
	}

	// Step 3 — Build a detailed prompt for the LLM
	Set prompt = "You are a technical documentation specialist for healthcare integration systems built on InterSystems IRIS Interoperability." _ $CHAR(10)
	If audienceInstructions '= "" {
		Set prompt = prompt _ "IMPORTANT AUDIENCE INSTRUCTION: " _ audienceInstructions _ $CHAR(10)
	}
	If TemplateText '= "" {
		// Analyze the template to produce a precise structural blueprint
		Set blueprint = ..AnalyzeTemplate(TemplateText)
		Set prompt = prompt _ "IMPORTANT: The user has provided a template document. An analysis of its exact structure is below." _ $CHAR(10)
		Set prompt = prompt _ "You MUST follow this structural blueprint precisely — match every heading level, content format," _ $CHAR(10)
		Set prompt = prompt _ "bullet/list style, level of detail, and tone described. If the blueprint says a section uses" _ $CHAR(10)
		Set prompt = prompt _ "numbered steps, use numbered steps. If it says bullet points with bold labels, do that." _ $CHAR(10)
		Set prompt = prompt _ "ALWAYS use markdown heading syntax (# ## ###) for section titles." _ $CHAR(10) _ $CHAR(10)
		Set prompt = prompt _ "STRUCTURAL BLUEPRINT TO FOLLOW:" _ $CHAR(10) _ blueprint _ $CHAR(10) _ $CHAR(10)
		Set prompt = prompt _ "Now generate documentation for the following IRIS production using that exact structure:" _ $CHAR(10)
	} Else {
		Set prompt = prompt _ "I am providing you with the full configuration of an IRIS Interoperability Production." _ $CHAR(10)
		Set prompt = prompt _ "Use markdown heading syntax (# ## ###) for all section titles." _ $CHAR(10)
	}
	Set prompt = prompt _ "Please generate comprehensive documentation covering:" _ $CHAR(10)
	Set prompt = prompt _ "1. The overall purpose of this production — what business or clinical problem does it solve?" _ $CHAR(10)
	Set prompt = prompt _ "2. Each component — name, type, what it does, and WHY it exists." _ $CHAR(10)
	Set prompt = prompt _ "3. How components connect — the overall data flow from entry to exit." _ $CHAR(10)
	Set prompt = prompt _ "4. The significance of key configuration settings." _ $CHAR(10)
	Set prompt = prompt _ "5. What would be impacted if any component were removed or disabled." _ $CHAR(10)
	Set prompt = prompt _ "6. If referencedTransforms are present in the configuration: for each DTL document in detail —" _ $CHAR(10)
	Set prompt = prompt _ "   a. What message type it transforms FROM and TO" _ $CHAR(10)
	Set prompt = prompt _ "   b. Each significant field mapping — what field is mapped, from where, to where, and why" _ $CHAR(10)
	Set prompt = prompt _ "   c. Any conditional logic applied during transformation" _ $CHAR(10)
	Set prompt = prompt _ "   d. What would break if this transform were missing or incorrect" _ $CHAR(10)
	Set prompt = prompt _ "Write in clear plain English for both technical and non-technical readers." _ $CHAR(10)
	If UserInstructions '= "" {
		Set prompt = prompt _ $CHAR(10) _ "IMPORTANT: The user had a conversation with you before generating this document. Here are their messages — they may contain specific feedback, preferences, or instructions about how the documentation should be written. Follow any guidance they provided:" _ $CHAR(10)
		Set prompt = prompt _ UserInstructions _ $CHAR(10)
	}
	Set prompt = prompt _ "Here is the production configuration including any referenced data transforms: " _ $CHAR(10) _ summary.%ToJSON()

	// Step 3 — Verify API key is available
	Set apiKey = $SYSTEM.Util.GetEnviron("OPENAI_API_KEY")
	If apiKey = "" {
		Quit {"error": "OPENAI_API_KEY is not set. Add your OpenAI API key to the .env file in the project root and restart the container."}
	}

	// Step 4 — Call the LLM and return the generated documentation
	Set result = ""
	Try {
		Set provider = ##class(%AI.Provider).Create("openai", {"api_key": (apiKey)})
		Set agent = ##class(%AI.Agent).%New(provider)
		Set agent.Model = "gpt-4o"
		Set agent.SystemPrompt = "You are a technical documentation specialist for healthcare integration systems built on InterSystems IRIS."
		Set session = agent.CreateSession()
		Set response = agent.Chat(session, prompt)
		Set result = {"production": (ProductionName), "documentation": (response.Content)}
	} Catch ex {
		Set result = {"error": (ex.DisplayString())}
	}
	Quit result
}

}
