import { createDocsEditor } from './docs-editor.mjs';

// Isolated local Chromium loads the same adapter and complete bytes as the editor.
window.renderDocument = async data => {
  const bytes = Uint8Array.from(atob(data), c => c.charCodeAt(0));
  const editor = await createDocsEditor({
    host: document.querySelector('#document-host'), toolbar: document.querySelector('#document-toolbar'),
    docx: new Blob([bytes], { type: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' }),
  });
  await document.fonts.ready;
  window.documentRenderer = editor;
  return editor.inspect();
};
