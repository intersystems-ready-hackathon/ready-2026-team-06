# IRIS Doc — Architecture Overview

**What is IRIS Doc?**
IRIS Doc is an AI-powered documentation assistant built on InterSystems IRIS. It reads the live configuration of any integration workflow inside IRIS and automatically generates professional, plain-English documentation explaining what it does, why it exists, and how the pieces fit together. A non-technical user can open a browser, select a component, and download a formatted document — no coding required.

---

## The Problem It Solves

Healthcare integration systems built on IRIS are complex. They contain hundreds of components — file listeners, routing engines, data transformers, output operations — each with configuration settings that define how data moves through the system. Documentation for these components is almost always out of date, incomplete, or written only for developers.

IRIS Doc solves this by reading the live system and writing the documentation automatically. Every document generated reflects what is actually configured right now, not what someone wrote down six months ago.

---

## The Four Layers

The application is built in four distinct layers. Each layer has a specific job. Together they take a user's plain English request and turn it into a downloadable document.

---

### Layer 1 — The Data Layer (InterSystems IRIS)

**What it is:** The foundation. This is the IRIS For Health instance running in a Docker container on your machine or server.

**What it holds:** Every production, Business Service, Business Process, Business Operation, DTL, and BPL that exists in the system — along with all their configuration settings, connection details, and metadata.

**What it does in this application:** When a document is requested, this layer is queried directly. It returns the live, real-time configuration of whatever component was selected. Nothing is cached or pre-loaded — every generation reads from the source of truth.

**Why it matters:** Because the documentation is generated from live data, it can never go stale. The moment someone adds a component or changes a setting, the next document generated will reflect that change automatically.

---

### Layer 2 — The Tool Layer (AppAgent.Tools.ProductionDocs)

**What it is:** A set of ObjectScript classes that know how to read IRIS configuration data and prepare it for the AI.

**What it does:** These classes contain specific methods — each one responsible for a single task:
- List all available productions in a namespace
- Read all components inside a production
- Read the settings on each component
- Read the source code of a DTL or BPL
- Pass all of that to the AI with instructions on what to write

**Think of it like:** A researcher. It goes into the filing cabinet (IRIS), pulls out exactly the right documents, and hands them to the writer (the AI) with a brief explaining what needs to be documented.

**Why it matters:** The AI cannot directly access IRIS. These tools are the bridge between the raw system data and the intelligence that interprets it. Without this layer, the AI would have nothing to work with.

---

### Layer 3 — The Intelligence Layer (OpenAI GPT-4o via AI Hub)

**What it is:** The AI model — GPT-4o — accessed through InterSystems AI Hub, which is built into the IRIS instance.

**What it does:** Receives the raw configuration data from the Tool Layer and writes the documentation. It understands what each component type does in a healthcare integration context, can explain settings in plain English, and produces structured, readable prose.

It also powers the chat interface — answering questions about productions, explaining components, and guiding users toward what they want before they generate a document.

**Think of it like:** The writer. Given a stack of technical notes about a system, it produces a document a non-technical reader can understand.

**Why it matters:** Without the AI, this application would only be able to display raw configuration data — the same information already visible in the IRIS Management Portal. The AI is what transforms that data into meaningful, readable documentation.

**Template awareness:** If the user uploads an example document, the AI reads its structure, tone, and formatting before writing. The output then mirrors the style of that template — same section headings, same level of detail, same voice.

---

### Layer 4 — The Interface Layer (React UI + REST API)

**What it is:** Two things working together:

1. **The REST API** (AppAgent.REST) — a set of HTTP endpoints built inside IRIS that receive requests from the browser and coordinate the other layers. It handles everything from listing available namespaces to generating the final document file.

2. **The React UI** (iris-doc-ui) — the browser-based interface the user actually sees and interacts with.

**What the user sees and does:**
- Select a namespace (the IRIS environment to look in)
- Select a type — Production, DTL, or BPL
- Select the specific component from a live dropdown
- Choose a file format — PDF, DOCX, or TXT
- Optionally upload a template document to match its style
- Click Preview to see an outline before committing
- Click Download to generate and receive the final document
- Use the chat panel to ask questions about any production

**Why it matters:** This layer is what makes the application accessible to non-developers. Without it, everything that was built would only be usable through command-line terminal sessions — inaccessible to the project managers, team leads, and clinical stakeholders who need the documentation most.

---

## How a Document Gets Generated — End to End

```
User selects a production and clicks Download
            |
            v
React UI sends a request to the REST API
            |
            v
REST API calls the Tool Layer to read the production config from IRIS
            |
            v
Tool Layer queries IRIS and returns all components, settings, and metadata
            |
            v
REST API passes the config + any template the user uploaded to the AI
            |
            v
AI writes comprehensive plain-English documentation
            |
            v
REST API passes the text to the document formatter (Python)
            |
            v
Formatter produces a PDF, DOCX, or TXT file with proper headings and formatting
            |
            v
File is returned to the browser as a download
```

The entire process — from button click to downloaded file — typically takes 30 to 60 seconds.

---

## The Chat Feature

In addition to document generation, the application includes a conversational chat panel. This uses the same AI and the same tool layer, but instead of generating a document it answers questions.

A user can ask things like:
- *"What productions are available in the IRISAPP namespace?"*
- *"What components are in the FoundationProduction?"*
- *"What does the TestFileIN_Router do?"*

The chat maintains context across a conversation — so follow-up questions work naturally without having to repeat yourself. Sessions persist for 24 hours.

The chat is intentionally kept lightweight. It uses only the fast read tools so responses come back in seconds. The heavier AI work of writing full documentation is reserved for the dedicated Download and Preview buttons.

---

## What Makes This Different

Most documentation tools require someone to write the documentation manually, or at best help format something a human has already written. IRIS Doc is different in three specific ways:

**1. It reads live data.** Documentation is generated from what is actually in the system right now — not from a snapshot, not from a spec document written before the system was built.

**2. It explains the why.** Standard tools can display configuration values. IRIS Doc explains what those values mean, why the component exists, and what would happen if it were removed. That explanation is what makes documentation useful to non-technical readers.

**3. It adapts to your style.** Upload an example document and every piece of generated documentation will follow its structure and tone. Teams that have existing documentation standards can maintain them automatically.

---

## Technology Summary

| Component | Technology | Purpose |
|-----------|-----------|---------|
| IRIS For Health | InterSystems IRIS 2026.2 | Data source and runtime environment |
| AI Hub | InterSystems AI Hub (built into IRIS) | LLM provider abstraction |
| Language Model | OpenAI GPT-4o | Documentation writing and chat |
| Tool Classes | ObjectScript (AppAgent.Tools.ProductionDocs) | IRIS data access layer |
| REST API | ObjectScript (AppAgent.REST) | Bridge between UI and IRIS |
| Document Formatter | Python (reportlab, python-docx) | PDF and DOCX generation |
| User Interface | React (iris-doc-ui) | Browser-based user experience |
| Container | Docker | Portable deployment |
