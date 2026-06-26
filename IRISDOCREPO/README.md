# IRIS Doc — AI-Powered Documentation Generator

An AI documentation assistant for InterSystems IRIS that reads live production configurations and generates professional, audience-specific documentation automatically.

## What It Does

- Reads IRIS Interoperability Productions, DTLs, and BPLs in real time
- Generates formatted PDF, DOCX, and TXT documents
- Tailors output to the reader — Developer, Architect, Project Manager, or Clinical Stakeholder
- Discovers DTLs referenced inside business rules automatically
- Supports template matching — upload an existing document and new docs follow its style
- Includes a conversational chat interface for exploring productions
- Chat feedback carries into the next generated document

## Requirements

- InterSystems IRIS For Health or HealthShare (2024.1+) with AI Hub
- OpenAI API key (GPT-4o)
- Python 3.10+ with pip (included in IRIS containers)
- Node.js 18+ (for the React UI, development only)

## Quick Start

### 1. Clone the repo

```bash
git clone https://github.com/baze730-ui/iris-doc-app.git
cd iris-doc-app
```

### 2. Install on IRIS

Copy the `src/AppAgent/` folder to your IRIS server and run the installer:

```bash
cd src/AppAgent
chmod +x install.sh
./install.sh /path/to/AppAgent IRISAPP
```

Or load manually in an IRIS terminal:

```objectscript
Set $NAMESPACE = "IRISAPP"
Do $System.OBJ.LoadDir("/path/to/AppAgent/", "ck", , 1)
```

### 3. Install Python dependencies

```bash
pip3 install reportlab python-docx pypdf --break-system-packages
```

### 4. Set your OpenAI API key

Set the `OPENAI_API_KEY` environment variable on your IRIS server:

```bash
export OPENAI_API_KEY=sk-your-key-here
```

### 5. Create the web application

In the IRIS Management Portal:

1. Go to **System Administration > Security > Applications > Web Applications**
2. Create `/csp/appagent`
3. Set:
   - Namespace: `IRISAPP` (or wherever you loaded the classes)
   - Dispatch Class: `AppAgent.REST`
   - Match Roles: `:%All`

### 6. Deploy the React UI

**For development:**
```bash
cd iris-doc-ui
npm install
npm start
```
Access at `http://localhost:3000`

**For production:**
```bash
cd iris-doc-ui
npm install
npm run build
```
Copy the contents of `build/` to your IRIS CSP directory or deploy behind a web server with a reverse proxy to `/csp/appagent/`.

### 7. Verify

Open the app in a browser. Select a namespace, choose a production, and click Download. A PDF should generate within 30-60 seconds.

## Project Structure

```
src/AppAgent/
  Agent.cls              — AI agent with system prompt and tool configuration
  ChatToolSet.cls        — Lightweight toolset for fast chat responses
  ToolSet.cls            — Full toolset including documentation generation
  REST.cls               — REST API endpoints
  Tools/
    ProductionDocs.cls   — Core tool class: reads IRIS data, calls LLM, generates docs
    FormBuilder.cls      — Form builder tool (separate feature)
  docgen.py              — Python document formatter (PDF, DOCX, TXT)
  extract_text.py        — Python template text extractor
  install.sh             — Installation script

iris-doc-ui/
  src/
    App.js               — React UI
    App.css              — Styling
    api.js               — REST API client
  package.json           — Node.js dependencies + proxy config
```

## REST API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/csp/appagent/health` | Health check |
| GET | `/csp/appagent/namespaces` | List all IRIS namespaces |
| GET | `/csp/appagent/list?type=X&namespace=Y` | List productions, DTLs, or BPLs |
| POST | `/csp/appagent/chat` | Send a chat message (session-aware) |
| POST | `/csp/appagent/preview` | Generate a document outline |
| POST | `/csp/appagent/document` | Generate and download a document |
| POST | `/csp/appagent/upload-template` | Upload a template file for style matching |

## Configuration

The only required configuration is the `OPENAI_API_KEY` environment variable. Everything else — which namespaces exist, what productions are available, what components they contain — is read live from the IRIS instance at request time.

## License

MIT
