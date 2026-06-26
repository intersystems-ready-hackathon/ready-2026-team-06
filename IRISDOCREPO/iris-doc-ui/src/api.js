import axios from 'axios';

const BASE_URL = '/csp/appagent';
const AUTH = 'Basic ' + btoa('SuperUser:SYS');

const client = axios.create({
  baseURL: BASE_URL,
  headers: { Authorization: AUTH },
  timeout: 300000,
});

export const getNamespaces = () => client.get('/namespaces');

export const listTargets = (type, namespace) =>
  client.get('/list', { params: { type, namespace } });

export const chat = (message, sessionId = null, namespace = null, docType = null, component = null) =>
  client.post('/chat', {
    message,
    ...(sessionId ? { sessionId } : {}),
    ...(namespace ? { namespace } : {}),
    ...(docType ? { docType } : {}),
    ...(component ? { component } : {}),
  });

export const previewDocument = (target, type, namespace) =>
  client.post('/preview', { target, type, namespace });

export const uploadTemplate = (file) => {
  const formData = new FormData();
  formData.append('file', file);
  return client.post('/upload-template', formData, {
    headers: { 'Content-Type': 'multipart/form-data' },
  });
};

export const downloadDocument = async (target, type, format, namespace, templateText = '', audience = 'developer', sessionId = null) => {
  const response = await client.post(
    '/document',
    { target, type, format, namespace, templateText, audience, ...(sessionId ? { sessionId } : {}) },
    { responseType: 'blob' }
  );
  const url = URL.createObjectURL(response.data);
  const a = document.createElement('a');
  a.href = url;
  a.download = `${type.toUpperCase()}Docs_${target.replace(/\./g, '_')}.${format}`;
  document.body.appendChild(a);
  a.click();
  document.body.removeChild(a);
  URL.revokeObjectURL(url);
};
