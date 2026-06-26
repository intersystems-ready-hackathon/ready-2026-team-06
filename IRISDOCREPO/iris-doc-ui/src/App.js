import { useState, useEffect, useRef } from 'react';
import { getNamespaces, listTargets, chat, previewDocument, uploadTemplate, downloadDocument } from './api';
import './App.css';

export default function App() {
  const [namespaces, setNamespaces] = useState([]);
  const [namespace, setNamespace] = useState('IRISAPP');
  const [docType, setDocType] = useState('production');
  const [targets, setTargets] = useState([]);
  const [target, setTarget] = useState('');
  const [format, setFormat] = useState('pdf');
  const [audience, setAudience] = useState('developer');
  const [templateFile, setTemplateFile] = useState(null);
  const [templateText, setTemplateText] = useState('');
  const [templateUploading, setTemplateUploading] = useState(false);
  const cleanChatText = (text) => {
    if (!text) return text;
    return text
      .replace(/^#{1,4}\s+/gm, '')         // remove ## heading markers
      .replace(/\*\*(.+?)\*\*/g, '$1')      // remove **bold** markers
      .replace(/\*(.+?)\*/g, '$1')          // remove *italic* markers
      .replace(/`([^`]+)`/g, '"$1"')        // convert `backtick` to "quotes"
      .replace(/`/g, '');                    // remove any remaining backticks
  };

  const [sessionId, setSessionId] = useState(null);
  const [messages, setMessages] = useState([]);
  const [input, setInput] = useState('');
  const [chatLoading, setChatLoading] = useState(false);
  const [docLoading, setDocLoading] = useState(false);
  const [previewLoading, setPreviewLoading] = useState(false);
  const [previewData, setPreviewData] = useState(null);
  const chatEndRef = useRef(null);
  const fileInputRef = useRef(null);

  useEffect(() => {
    getNamespaces()
      .then(r => {
        const ns = r.data.namespaces || [];
        setNamespaces(ns);
        const hasIrisapp = ns.find(n => n.name === 'IRISAPP');
        setNamespace(hasIrisapp ? 'IRISAPP' : (ns[0]?.name || ''));
      })
      .catch(() => {});
  }, []);

  useEffect(() => {
    if (!namespace) return;
    setTargets([]);
    setTarget('');
    listTargets(docType, namespace)
      .then(r => {
        let items = [];
        if (docType === 'production') items = r.data.productions || [];
        else if (docType === 'dtl') items = r.data.transformations || [];
        else if (docType === 'bpl') items = r.data.processes || [];
        setTargets(items);
        if (items.length) setTarget(items[0].name);
      })
      .catch(() => {});
  }, [namespace, docType]);

  useEffect(() => {
    chatEndRef.current?.scrollIntoView({ behavior: 'smooth' });
  }, [messages]);

  const sendMessage = async () => {
    if (!input.trim() || chatLoading) return;
    const userMsg = input.trim();
    setInput('');
    setMessages(prev => [...prev, { role: 'user', text: userMsg }]);
    setChatLoading(true);
    try {
      const r = await chat(userMsg, sessionId, namespace, docType, target);
      if (r.data.sessionId) setSessionId(r.data.sessionId);
      setMessages(prev => [...prev, { role: 'agent', text: r.data.response || r.data.error }]);
    } catch {
      setMessages(prev => [...prev, { role: 'agent', text: 'Error: Could not reach the agent.', error: true }]);
    }
    setChatLoading(false);
  };

  const handleKeyDown = (e) => {
    if (e.key === 'Enter' && !e.shiftKey) {
      e.preventDefault();
      sendMessage();
    }
  };

  const handleTemplateUpload = async (e) => {
    const file = e.target.files[0];
    if (!file) return;
    setTemplateFile(file);
    setTemplateUploading(true);
    try {
      const r = await uploadTemplate(file);
      setTemplateText(r.data.templateText || '');
    } catch {
      setTemplateText('');
      setTemplateFile(null);
    }
    setTemplateUploading(false);
  };

  const handlePreview = async () => {
    if (!target || previewLoading) return;
    setPreviewLoading(true);
    try {
      const r = await previewDocument(target, docType, namespace);
      setPreviewData(r.data);
    } catch {
      setPreviewData({ error: 'Could not generate preview.' });
    }
    setPreviewLoading(false);
  };

  const handleDownload = async () => {
    if (!target || docLoading) return;
    setDocLoading(true);
    setPreviewData(null);
    try {
      await downloadDocument(target, docType, format, namespace, templateText, audience, sessionId);
      setMessages(prev => [...prev, {
        role: 'agent',
        text: `Documentation for ${docType.toUpperCase()} "${target}" downloaded as ${format.toUpperCase()}.`
      }]);
    } catch {
      setMessages(prev => [...prev, {
        role: 'agent',
        text: 'Error generating document. Check that the target exists and the API key is valid.',
        error: true
      }]);
    }
    setDocLoading(false);
  };

  return (
    <div className="app">
      {/* Preview Modal */}
      {previewData && (
        <div className="modal-overlay" onClick={() => setPreviewData(null)}>
          <div className="modal" onClick={e => e.stopPropagation()}>
            <div className="modal-header">
              <span>Document Preview</span>
              <button className="modal-close" onClick={() => setPreviewData(null)}>✕</button>
            </div>

            {previewData.error ? (
              <div className="modal-error">{previewData.error}</div>
            ) : previewData.outline ? (
              <div className="modal-body">
                <div className="preview-title">{previewData.outline.title}</div>
                <div className="preview-summary">{previewData.outline.summary}</div>
                <div className="preview-sections-label">SECTIONS</div>
                <div className="preview-sections">
                  {(previewData.outline.sections || []).map((s, i) => (
                    <div key={i} className="preview-section">
                      <div className="preview-section-heading">{s.heading}</div>
                      <div className="preview-section-desc">{s.description}</div>
                    </div>
                  ))}
                </div>
                {previewData.outline.estimatedPages && (
                  <div className="preview-pages">
                    Estimated length: ~{previewData.outline.estimatedPages} pages
                  </div>
                )}
              </div>
            ) : (
              <div className="modal-error">Unexpected response format.</div>
            )}

            <div className="modal-footer">
              <button className="modal-cancel" onClick={() => setPreviewData(null)}>Close</button>
              <button
                className="modal-download"
                onClick={() => { setPreviewData(null); handleDownload(); }}
                disabled={docLoading}
              >
                {docLoading ? 'Generating...' : 'Download Document'}
              </button>
            </div>
          </div>
        </div>
      )}

      <aside className="sidebar">
        <div className="sidebar-header">
          <div className="logo">IRIS Doc</div>
          <div className="logo-sub">Documentation Assistant</div>
        </div>

        <div className="section-label">GENERATE DOCUMENT</div>

        <div className="field">
          <label>Namespace</label>
          <select value={namespace} onChange={e => setNamespace(e.target.value)}>
            {namespaces.map(n => (
              <option key={n.name} value={n.name}>{n.name}</option>
            ))}
          </select>
        </div>

        <div className="field">
          <label>Type</label>
          <select value={docType} onChange={e => setDocType(e.target.value)}>
            <option value="production">Production</option>
            <option value="dtl">DTL</option>
            <option value="bpl">BPL</option>
          </select>
        </div>

        <div className="field">
          <label>Component</label>
          <select value={target} onChange={e => setTarget(e.target.value)}>
            {targets.length === 0
              ? <option value="">None found</option>
              : targets.map(t => <option key={t.name} value={t.name}>{t.name}</option>)
            }
          </select>
        </div>

        <div className="field">
          <label>Format</label>
          <select value={format} onChange={e => setFormat(e.target.value)}>
            <option value="pdf">PDF</option>
            <option value="docx">DOCX</option>
            <option value="txt">TXT</option>
          </select>
        </div>

        <div className="field">
          <label>Audience</label>
          <select value={audience} onChange={e => setAudience(e.target.value)}>
            <option value="developer">Developer</option>
            <option value="architect">Architect</option>
            <option value="project_manager">Project Manager</option>
            <option value="clinical">Clinical Stakeholder</option>
          </select>
        </div>

        <div className="field">
          <label>Template Document (optional)</label>
          <div
            className={`upload-zone ${templateFile ? 'uploaded' : ''}`}
            onClick={() => fileInputRef.current?.click()}
          >
            {templateUploading
              ? 'Uploading...'
              : templateFile
                ? `✓ ${templateFile.name}`
                : 'Click to upload .txt, .docx, or .pdf'
            }
            <input
              ref={fileInputRef}
              type="file"
              accept=".txt,.docx,.pdf"
              style={{ display: 'none' }}
              onChange={handleTemplateUpload}
            />
          </div>
          {templateFile && (
            <button
              className="clear-template"
              onClick={() => { setTemplateFile(null); setTemplateText(''); }}
            >
              Remove template
            </button>
          )}
        </div>

        <div className="button-group">
          <button
            className="preview-btn"
            onClick={handlePreview}
            disabled={previewLoading || !target}
          >
            {previewLoading ? 'Loading...' : 'Preview'}
          </button>
          <button
            className="download-btn"
            onClick={handleDownload}
            disabled={docLoading || !target}
          >
            {docLoading ? 'Generating...' : 'Download'}
          </button>
        </div>

        <div className="sidebar-hint">
          Preview shows the document outline before generating. Upload a template to match its style.
        </div>
      </aside>

      <main className="chat">
        <div className="chat-header">
          Production Documentation Assistant
        </div>

        <div className="chat-messages">
          {messages.length === 0 && (
            <div className="empty-state">
              <div className="empty-title">Ask me anything</div>
              <div className="empty-hint">Try: "What productions are available?"</div>
              <div className="empty-hint">Try: "Document the FoundationProduction"</div>
              <div className="empty-hint">Or use the panel on the left to generate a document.</div>
            </div>
          )}
          {messages.map((m, i) => (
            <div key={i} className={`message ${m.role}${m.error ? ' error' : ''}`}>
              <div className="message-label">{m.role === 'user' ? 'You' : 'Assistant'}</div>
              <div className="message-bubble">{m.role === 'agent' ? cleanChatText(m.text) : m.text}</div>
            </div>
          ))}
          {chatLoading && (
            <div className="message agent">
              <div className="message-label">Assistant</div>
              <div className="message-bubble thinking">Thinking...</div>
            </div>
          )}
          <div ref={chatEndRef} />
        </div>

        <div className="chat-input-area">
          <textarea
            value={input}
            onChange={e => setInput(e.target.value)}
            onKeyDown={handleKeyDown}
            placeholder="Ask about your IRIS productions..."
            rows={2}
            disabled={chatLoading}
          />
          <button onClick={sendMessage} disabled={chatLoading || !input.trim()}>
            Send
          </button>
        </div>
      </main>
    </div>
  );
}
