/// Lightweight toolset for the chat interface.
/// 
/// Exposes only the fast read-only methods from ProductionDocs — the ones that
/// query IRIS directly without making additional LLM calls.
/// GenerateDocumentation and GenerateComponentDocumentation are intentionally
/// excluded here. Those are reserved for the dedicated Download and Preview
/// buttons in the UI which have their own longer timeout budget.
Class AppAgent.ChatToolSet Extends %AI.ToolSet [ DependsOn = AppAgent.Tools.ProductionDocs ]
{

XData Definition [ MimeType = application/xml ]
{
<ToolSet>
    <Description>Fast read-only tools for querying IRIS productions, DTLs, and BPLs in conversation</Description>
    <Include Class="AppAgent.Tools.ProductionDocs"/>
    <Exclude Tool="GenerateDocumentation"/>
    <Exclude Tool="GenerateComponentDocumentation"/>
    <Exclude Tool="GeneratePreview"/>
</ToolSet>
}

}
