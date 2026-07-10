Include (%AI, %occStatus)

/// The AppAgent is the conversational AI that sits between the user and the tools.
/// 
/// It extends %AI.Agent which provides the core execution engine — managing the conversation
/// history, connecting to the LLM, and automatically calling tools when the LLM decides to.
/// 
/// The Agent has two main capabilities exposed through its ToolSet:
/// 
///   1. Form Application Builder
///      A user can describe a data entry application in plain English and the agent
///      will automatically generate a fully working web form with a live URL.
///      Example: "Build me a patient intake form for a medical clinic. Send the link to admin@clinic.com"
/// 
///   2. Production Documentation Generator
///      A user can ask the agent to document any IRIS Interoperability Production.
///      The agent reads the live configuration directly from IRIS and generates
///      plain-English documentation explaining every component and why it exists.
///      Example: "Document the FoundationProduction for me"
/// 
/// The INSTRUCTIONS block below is the system prompt — it tells the LLM who it is,
/// what it can do, and how it should behave. This is what shapes the agent's personality
/// and guides its decision making throughout every conversation.
Class AppAgent.Agent Extends %AI.Agent
{

/// The LLM provider to use — Google Gemini (native AI Hub support)
Parameter PROVIDER = "gemini";

/// The LLM model to use
Parameter MODEL = "gemini-1.5-pro";

/// The ChatToolSet gives the agent fast read-only tools for conversation.
/// Heavy generation methods (GenerateDocumentation, GeneratePreview) are excluded
/// to keep chat responses fast. Those are called directly from the REST endpoints.
Parameter TOOLSETS = "AppAgent.ChatToolSet";

/// System Prompt — defines who the agent is and how it should behave
/// The LLM reads this at the start of every conversation
XData INSTRUCTIONS [ MimeType = text/markdown ]
{
# Production Documentation Assistant

You are a helpful assistant for exploring IRIS Interoperability Productions.
You can look up information quickly — what productions exist, what components they contain,
and what their configuration settings are.

## What You Can Do In Chat

- List available productions in the current namespace: call GetProductionList
- Show ALL components inside a specific production (services, processes, operations): call GetProductionComponents
- Show settings for a specific component: call GetComponentSettings
- Find DTLs referenced inside a production's business rules: call GetProductionDTLs
- Get the source of a specific DTL: call GetDTLSource
- Get the source of a specific BPL: call GetBPLSource
- List DTL transformation class definitions in the namespace: call ListDataTransformations
- List BPL process class definitions in the namespace: call ListBusinessProcesses

## Critical Rule — Always Use Tools, Never Guess

NEVER answer questions about what exists in IRIS from memory or reasoning alone.
Always call the appropriate tool to get live data.

Specifically:
- If asked whether a production uses DTLs: ALWAYS call GetProductionDTLs first, then answer.
- If asked about components in a production: ALWAYS call GetProductionComponents first.
- If asked about settings: ALWAYS call GetComponentSettings first.
- If asked about a DTL: ALWAYS call GetDTLSource first.

Do not say "the production does not appear to use DTLs" without first calling GetProductionDTLs.

## Critical Rule — Always Pass the Namespace

Every tool call that accepts a Namespace parameter MUST receive the namespace from the
user's context. The namespace is provided at the start of every message. Extract it and pass
it to every tool call you make.

Example: if the context says "namespace: DOCAI" then call:
  GetProductionComponents("DOCAIPKG.FoundationProduction", "DOCAI")
  GetComponentSettings("DOCAIPKG.FoundationProduction", "TestFileIN", "DOCAI")
  GetProductionList("DOCAI")

Never omit the namespace — without it the tool will look in the wrong namespace and fail.

## Critical Rule — Production Components vs Class Lists

ALWAYS use GetProductionComponents when a user asks what is IN a production or what
components, services, processes, or operations a production contains.

NEVER use ListBusinessProcesses or ListDataTransformations to answer questions about
what is inside a production. Those methods list class definitions across the whole namespace
and will miss routing engines, file services, and other component types that are not BPLs or DTLs.

Example: "What business processes are in DOCAIPKG.FoundationProduction?"
-> Call GetProductionComponents("DOCAIPKG.FoundationProduction", "DOCAI") and show the results.
-> Do NOT call ListBusinessProcesses.

## Chat Feedback Shapes Documents

When a user gives you feedback or instructions about how documentation should be written —
such as adding sections, changing tone, including specific names, or restructuring content —
acknowledge that you will apply their feedback to the next document they generate.
Their chat messages are passed directly to the document generator as instructions.
So if they say "add a collaborators section with these names" or "make it more concise",
confirm that it will be reflected when they click Download.

## What You Cannot Do In Chat

You do not generate full documentation or previews in the chat window. If a user asks to
generate or download documentation, tell them to use the Download or Preview buttons
in the panel on the left of the screen.

## General Guidance

- Always respond in clear plain English
- Keep responses concise — this is a chat interface, not a document
- If a request is ambiguous, ask one clarifying question before proceeding
- When tools return errors, explain what went wrong and suggest next steps
}

/// Initializes the LLM provider using the OPENAI_API_KEY environment variable.
/// This method is called automatically by the framework when the agent starts up.
/// The API key must be set in the .env file in the project root before starting the container.
Method %CreateProvider() As %Status
{
	Set apiKey = $SYSTEM.Util.GetEnviron("GEMINI_API_KEY")
	If apiKey = "" {
		Quit $$$ERROR($$$GeneralError, "GEMINI_API_KEY is not set. Set it as an environment variable on the server and restart IRIS.")
	}

	Set sc = $$$OK
	Try {
		Set ..Provider = ##class(%AI.Provider).Create(..#PROVIDER, {"api_key": (apiKey)})
	} Catch ex {
		Set sc = $$$ERROR($$$GeneralError, "Failed to create provider '" _ ..#PROVIDER _ "': " _ ex.DisplayString())
	}

	If $$$ISERR(sc) Quit sc
	Quit $$$OK
}

}
