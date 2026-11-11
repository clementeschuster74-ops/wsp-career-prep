const DOCX = 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
const assets = new URL('./assets/superdoc/', import.meta.url);
let stylesReady;
async function loadRuntime() {
  let timeout;
  try {
    return await Promise.race([
      import(new URL('superdoc.js', assets).href),
      new Promise((_, reject) => { timeout = setTimeout(() => reject(new Error('Editor load timed out')), 30000); }),
    ]);
  }
  // Failed transitive imports also stay in the browser's module map. Reloading
  // after a failed open is safe: no editable document has been exposed yet.
  catch { throw failure('Document editor files could not load. Reload the editor to try again.', 'EDITOR_ASSETS_FAILED'); }
  finally { clearTimeout(timeout); }
}

function loadStyles() {
  if (stylesReady) return stylesReady;
  const links = ['superdoc.css', 'engine/style.css'].map(path => {
    const link = document.createElement('link');
    link.rel = 'stylesheet'; link.href = new URL(path, assets); link.dataset.superdoc = '';
    return link;
  });
  const cleanup = [];
  stylesReady = Promise.all(links.map(link => new Promise((resolve, reject) => {
    const timeout = setTimeout(() => reject(new Error('Document styles did not finish loading. Try opening again.')), 30000);
    cleanup.push(() => { clearTimeout(timeout); link.onload = null; link.onerror = null; });
    link.onload = () => { clearTimeout(timeout); resolve(); };
    link.onerror = () => { clearTimeout(timeout); reject(new Error('Document styles could not load. Try opening again.')); };
    document.head.append(link);
  }))).finally(() => cleanup.forEach(cancel => cancel())).catch(error => { links.forEach(link => link.remove()); stylesReady = null; throw error; });
  return stylesReady;
}

function failure(message, code) { return Object.assign(new Error(message), { code }); }

/** The live OOXML document owns content. Extracted text is only an AI projection. */
export async function createDocsEditor({ host, toolbar, docx, textOnly = false, onChange = () => {}, onError = () => {} }) {
  if (!(host instanceof HTMLElement) || !(toolbar instanceof HTMLElement)) throw new TypeError('Document host and toolbar are required.');
  if (!(docx instanceof Blob) || !docx.size) throw new TypeError('A complete DOCX Blob is required.');
  const [{ SuperDoc }, runtime] = await Promise.all([
    loadRuntime(),
    fetch(new URL('runtime.json', assets), { signal: AbortSignal.timeout(30000) }).then(response => { if (!response.ok) throw new Error('The document editor could not load. Try opening again.'); return response.json(); }),
    loadStyles(),
  ]);
  let instance, ready = false, composing = false, destroyed = false, pageCount = null, mode = 'editing';
  const compositionStart = () => { composing = true; };
  const compositionEnd = () => { composing = false; };
  host.addEventListener('compositionstart', compositionStart, true);
  host.addEventListener('compositionend', compositionEnd, true);
  await new Promise((resolve, reject) => {
    const timeout = setTimeout(() => reject(failure('The document did not finish opening. Your original file is unchanged.', 'OPEN_TIMEOUT')), 45000);
    const error = ({ error }) => { const problem = error instanceof Error ? error : new Error(String(error)); onError(problem); if (!ready) { clearTimeout(timeout); reject(problem); } };
    instance = new SuperDoc({
      selector: host, document: new File([docx], 'resume.docx', { type: DOCX }), documentMode: 'editing',
      user: { name: 'Resume author', email: 'local@resume.invalid' },
      uiDisplayFallbackFont: 'var(--ui-font, Arial, sans-serif)',
      ui: { toolbar: { container: toolbar, overflow: 'visible', responsiveTo: 'container', ...(textOnly ? { excludeItems: ['track-changes-accept-selection', 'track-changes-reject-selection', 'image', 'table', 'table-actions', 'table-of-contents', 'ai', 'document-mode', 'ruler', 'linked-style'] } : {}) }, comments: false, contextMenu: true },
      telemetry: { enabled: false },
      fonts: { families: [['garamond', 'Garamond'], ['times', 'Times New Roman'], ['georgia', 'Georgia'], ['arial', 'Arial'], ['verdana', 'Verdana'], ['courier', 'Courier New']].map(([id, family]) => ({ family, faces: [['regular', 400, 'normal'], ['bold', 700, 'normal'], ['italic', 400, 'italic'], ['bold-italic', 700, 'italic']].map(([face, weight, style]) => ({ source: new URL(`/fonts/${id}-${face}.ttf`, location.href).href, weight, style })) })) },
      workerUrls: { document: new URL(runtime.documentWorker, assets).href, reviewIndex: new URL(runtime.reviewWorker, assets).href },
      onReady: () => { ready = true; clearTimeout(timeout); resolve(); },
      onEditorUpdate: () => { if (ready && !destroyed) onChange(); },
      onPaginationUpdate: event => { pageCount = event.pageCount; },
      onException: error, onContentError: error,
    });
  }).catch(error => { destroyed = true; instance?.destroy(); host.removeEventListener('compositionstart', compositionStart, true); host.removeEventListener('compositionend', compositionEnd, true); throw error; });
  const api = () => { if (destroyed || !instance.activeEditor?.doc) throw failure('The document editor is not ready.', 'NOT_READY'); return instance.activeEditor.doc; };
  async function setMode(nextMode) {
    if (!['editing', 'viewing'].includes(nextMode)) throw new TypeError('Unknown document mode.');
    if (composing) throw failure('Finish the current text composition before switching editors.', 'COMPOSING');
    await instance.setDocumentMode(nextMode); mode = nextMode;
    // Vendor viewing surfaces use role=document, which does not allow aria-readonly.
    host.querySelectorAll('[role="document"][aria-readonly]').forEach(element => element.removeAttribute('aria-readonly'));
    toolbar.hidden = mode !== 'editing';
  }
  async function write(operation) {
    if (composing) throw failure('Finish the current text composition before applying changes.', 'COMPOSING');
    const restoreViewing = mode === 'viewing';
    if (restoreViewing) await setMode('editing');
    try { const result = await operation(); onChange(); return result; }
    finally { if (restoreViewing && !destroyed) await setMode('viewing'); }
  }
  async function inspect() {
    const extraction = await api().extract({});
    const info = await api().info({});
    if (String(extraction.revision) !== String(info.revision)) throw failure('The document changed while reading. Try again.', 'STALE_DOCUMENT');
    return { revision: String(info.revision), blocks: extraction.blocks.map(block => ({ ...block, id: block.nodeId })), info, extraction };
  }
  async function exportDocx() {
    if (composing) throw failure('Finish the current text composition before saving.', 'COMPOSING');
    const blob = await instance.export({ triggerDownload: false });
    if (!(blob instanceof Blob) || !blob.size) throw failure('The document could not be exported. Keep this tab open and retry.', 'EXPORT_FAILED');
    return blob;
  }
  async function capture() {
    const before = await inspect();
    const docx = await exportDocx();
    const after = await api().info({});
    if (before.revision !== String(after.revision)) throw failure('The document changed during saving. Retry the save.', 'STALE_DOCUMENT');
    return { docx, blocks: before.blocks, metadata: { engine: 'superdoc', engineVersion: runtime.superdoc, revision: before.revision }, assets: [] };
  }
  async function applyEdits({ revision, edits }, { authorize = () => true } = {}) {
    if (composing) throw failure('Finish the current text composition before applying changes.', 'COMPOSING');
    if (!Array.isArray(edits) || !edits.length || edits.length > 200) throw failure('The proposed edit batch is invalid.', 'INVALID_EDIT');
    const current = await inspect();
    if (String(revision) !== current.revision) throw failure('This proposal is stale. Review a new proposal for the current document.', 'STALE_DOCUMENT');
    const blocks = new Map(current.blocks.map(block => [block.id, block]));
    const steps = [];
    for (const [index, edit] of edits.entries()) {
      const block = blocks.get(edit.blockId);
      if (!block || !Number.isInteger(edit.from) || !Number.isInteger(edit.to) || edit.from < 0 || edit.to < edit.from || edit.to > block.text.length || typeof edit.text !== 'string' || typeof edit.expectedText !== 'string' || block.text.slice(edit.from, edit.to) !== edit.expectedText) throw failure('The selected text no longer maps reliably. Your document is unchanged.', 'AMBIGUOUS_MAPPING');
      if (edits.some((other, at) => at < index && other.blockId === edit.blockId && other.from < edit.to && edit.from < other.to)) throw failure('Overlapping proposed edits cannot be applied safely.', 'AMBIGUOUS_MAPPING');
      // Change only the differing span so untouched mixed formatting stays in place.
      let from = edit.from;
      const oldPoints = Array.from(edit.expectedText), newPoints = Array.from(edit.text);
      while (oldPoints.length && newPoints.length && oldPoints[0] === newPoints[0]) { from += oldPoints.shift().length; newPoints.shift(); }
      while (oldPoints.length && newPoints.length && oldPoints.at(-1) === newPoints.at(-1)) { oldPoints.pop(); newPoints.pop(); }
      let before = oldPoints.join(''), text = newPoints.join('');
      if (!before && !text) continue;
      // v2 atomic plans require selectors, not raw ranges or revision-bound refs.
      // Include one adjacent code point for an insertion so style is inherited.
      if (!before) {
        if (from < block.text.length) { before = Array.from(block.text.slice(from))[0]; text += before; }
        else { before = Array.from(block.text.slice(0, from)).at(-1); if (!before) throw failure('An empty paragraph has no safe AI text anchor.', 'AMBIGUOUS_MAPPING'); from -= before.length; text = before + text; }
      }
      // A short changed span ("a" in "Led a team", "d" in "build") occurs many times in its block. Widen it one
      // code point at a time, to the right and then to the left, until it is the block's only occurrence.
      while (block.text.indexOf(before) !== block.text.lastIndexOf(before) && (from > 0 || from + before.length < block.text.length)) {
        if (from + before.length < block.text.length) { const next = Array.from(block.text.slice(from + before.length))[0]; before += next; text += next; }
        else { const previous = Array.from(block.text.slice(0, from)).at(-1); before = previous + before; text = previous + text; from -= previous.length; }
      }
      const matches = await api().query.match({ select: { type: 'text', pattern: before, caseSensitive: true }, within: { kind: 'block', nodeType: block.type, nodeId: edit.blockId } });
      const candidates = matches.items.filter(item => item.blocks?.length === 1 && item.blocks[0].blockId === edit.blockId && item.blocks[0].range.start === from && item.blocks[0].range.end === from + before.length);
      if (candidates.length !== 1 || matches.total !== 1) throw failure('The selected text has no unique document anchor.', 'AMBIGUOUS_MAPPING');
      const runs = candidates[0].blocks[0].runs;
      if (new Set(runs.map(run => JSON.stringify([run.styleId || null, run.styles]))).size > 1) throw failure('This change crosses mixed formatting. Edit that range in Docs to retain its styling.', 'AMBIGUOUS_FORMATTING');
      steps.push({ id: `resume-edit-${index}`, op: 'text.rewrite', where: { by: 'select', select: { type: 'text', pattern: before, caseSensitive: true }, within: { kind: 'block', nodeType: block.type, nodeId: edit.blockId }, require: 'exactlyOne' }, args: { replacement: { text }, style: { inline: { mode: 'preserve', onNonUniform: 'error' }, paragraph: { mode: 'preserve' } } } });
    }
    if (!steps.length) return { noop: true };
    return write(async () => {
      if (!authorize()) throw failure('The proposal or permissions changed before applying. Request a fresh proposal.', 'AUTHORIZATION_REVOKED');
      const receipt = await api().mutations.apply({ expectedRevision: current.revision, atomic: true, changeMode: 'direct', steps });
      if (receipt?.success !== true) throw failure('The document rejected these changes. Keep your draft and review a fresh proposal.', 'EDIT_REJECTED');
      return receipt;
    });
  }
  return {
    inspect, capture, exportDocx, applyEdits,
    get instance() { return instance; },
    get composing() { return composing; },
    async setVisible(visible) {
      if (composing) throw failure('Finish the current text composition before switching editors.', 'COMPOSING');
      host.hidden = !visible; toolbar.hidden = !visible || mode !== 'editing';
      if (visible) { await new Promise(resolve => requestAnimationFrame(resolve)); window.dispatchEvent(new Event('resize')); }
    },
    setMode,
    undo: () => write(() => api().history.undo()), redo: () => write(() => api().history.redo()),
    async getPages() {
      const info = await api().info({});
      const elements = [...host.querySelectorAll('.superdoc-page')];
      return { count: info.counts.pages ?? pageCount ?? elements.length, elements, geometry: elements.map(element => ({ width: element.offsetWidth, height: element.offsetHeight, painted: element.childElementCount > 0 })) };
    },
    getHtml: () => api().getHtml({}),
    destroy() { destroyed = true; host.removeEventListener('compositionstart', compositionStart, true); host.removeEventListener('compositionend', compositionEnd, true); instance.destroy(); },
  };
}
