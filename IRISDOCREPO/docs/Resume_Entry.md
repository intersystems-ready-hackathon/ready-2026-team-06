# Resume Entry

---

**AI-Powered Healthcare Integration Documentation Platform** | InterSystems IRIS Hackathon
*Personal Project / Hackathon*

Built a full-stack AI documentation assistant on InterSystems IRIS For Health that automatically generates professional, audience-specific documentation for healthcare integration systems from live configuration data. The application reads IRIS Interoperability Productions, DTLs, and BPLs in real time and uses GPT-4o via the InterSystems AI Hub to produce formatted PDF, DOCX, and TXT documents tailored to the reader — developer, architect, project manager, or clinical stakeholder.

**Key contributions:**
- Designed and implemented an AI agent tool layer in ObjectScript (AppAgent.Tools.ProductionDocs) that reads live IRIS production configurations, parses business rules to discover referenced DTLs, and feeds structured data to the LLM for documentation generation
- Built a REST API in ObjectScript (AppAgent.REST) exposing chat, document generation, preview, namespace browsing, and template upload endpoints — serving as the bridge between the React frontend and the IRIS backend
- Developed a conversational AI chat interface with persistent session context, namespace awareness, and component-level context injection so the agent always answers in the context of what the user is currently viewing
- Engineered a Python document formatter (reportlab, python-docx) that converts LLM-generated markdown into properly formatted, production-quality PDFs and DOCX files with correct heading hierarchy, bold rendering, and special character handling
- Built a React UI with dynamic namespace/type/component selectors that query live IRIS data, a document preview modal, template upload for style matching, audience selection, and a real-time chat panel
- Implemented cross-namespace querying in ObjectScript to support documentation generation across any namespace in the IRIS instance without code changes

**Technologies:** InterSystems IRIS For Health, InterSystems AI Hub, ObjectScript, OpenAI GPT-4o, Python (reportlab, python-docx), React, REST APIs, Docker, HL7 v2, IRIS Interoperability (DTL, BPL, Productions)
