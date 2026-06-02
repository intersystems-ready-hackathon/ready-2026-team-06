/// Packages the ProductionDocs tool into a single discoverable surface for the Agent.
/// 
/// A ToolSet is a container that groups one or more Tool classes together and hands
/// them to the Agent as a single unit. The Agent registers this ToolSet once and
/// automatically gains access to every method inside every included Tool class.
/// 
/// This ToolSet includes:
///   AppAgent.Tools.ProductionDocs — reads and documents IRIS Interoperability Productions
Class AppAgent.ToolSet Extends %AI.ToolSet [ DependsOn = AppAgent.Tools.ProductionDocs ]
{

XData Definition [ MimeType = application/xml ]
{
<ToolSet>
    <Description>Tools for reading and generating plain-English documentation for IRIS Interoperability Productions</Description>
    <Include Class="AppAgent.Tools.ProductionDocs"/>
</ToolSet>
}

}
