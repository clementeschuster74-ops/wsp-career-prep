import { createDocsEditor } from './docs-editor.mjs';
import { DocumentStore, DOCUMENT_BACKUP_KIND } from './document-store.mjs';
import { seedMappings, deriveResume, planFieldChanges, acceptFieldChanges } from './document-mapping.mjs';
import { ResumeStore, deepClone, findNode, uid } from './state.mjs';
import { loadCoachRichText } from './coach-renderer.mjs';

const DOCX = 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
const escape = value => String(value ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
let renderCoachRichText = value => escape(value).replace(/\n/g, '<br>');
const blob64 = blob => new Promise((resolve, reject) => { const reader = new FileReader(); reader.onload = () => resolve(reader.result.split(',')[1]); reader.onerror = reject; reader.readAsDataURL(blob); });
const digest = async blob => [...new Uint8Array(await crypto.subtle.digest('SHA-256', await blob.arrayBuffer()))].map(byte => byte.toString(16).padStart(2, '0')).join('');

export function createDocumentWorkspace({ store, api, download, notify, onProjection, onStatus, onFinish }) {
  const documents = new DocumentStore();
  const root = document.querySelector('#docs-workspace');
  const $ = selector => root.querySelector(selector);
  let editor, resumeId = '', mapping, inspection, captured, ref, dirty = false, timer, pending, opening;
  let mode = 'docs', error = '', proposed, request, draftRevision = 0, suppressChange = false;
  let messages = [], coachDraft = '', allowMultipage = false, projectionComplete = false;
  let originalResume, migrationId, returnToResume = false, finishing, openOptions, reloadEditor = false;
  const fieldDrafts = new Map();
  root.innerHTML = `
    <section id="docs-loading" class="docs-loading" role="status" aria-live="polite" hidden><p id="docs-loading-message">Opening the complete document…</p><div class="loading-paper" aria-hidden="true"><span></span><span></span><span></span><span></span><span></span><span></span></div><button type="button" id="docs-open-retry" class="secondary" hidden>Try opening again</button></section>
    <div class="docs-actions">
      <div role="group" aria-label="Document history"><button type="button" id="docs-undo" class="quiet">Undo</button><button type="button" id="docs-redo" class="quiet">Redo</button><button type="button" id="docs-history" class="quiet">Version history</button></div>
      <div class="docs-file-actions"><label class="docs-multipage"><input type="checkbox" id="docs-multipage">Allow multipage exports</label><button type="button" id="docs-open" class="secondary">Open DOCX</button><input type="file" id="docs-file" accept=".docx" hidden></div>
    </div>
    <div id="docs-error" class="docs-notice" role="alert" hidden><p></p><div><button type="button" id="docs-retry" class="secondary">Retry save</button><button type="button" id="docs-recover" class="secondary">Download draft DOCX</button><button type="button" id="docs-save-copy" class="secondary">Save draft as a copy</button></div></div>
    <div id="docs-recovery-drafts" class="docs-notice" hidden></div>
    <div class="docs-layout">
      <aside id="docs-ai-panel" aria-label="AI editor" hidden>
        <div class="docs-ai-tabs" role="group" aria-label="AI editor tools"><button type="button" id="docs-show-coach" aria-pressed="true">Coach</button><button type="button" id="docs-show-fields" aria-pressed="false">Resume fields</button></div>
        <p id="docs-analysis-state" class="docs-analysis-state" role="status"></p>
        <section id="docs-coach" aria-label="Document Coach">
          <div id="docs-messages" role="log" aria-label="Coach conversation"></div>
          <div id="docs-proposal" hidden></div>
          <form id="docs-coach-form"><label for="docs-coach-input" class="visually-hidden">Message Coach</label><textarea id="docs-coach-input" rows="3" maxlength="8000" placeholder="Ask Coach about this resume…"></textarea><div class="docs-coach-controls"><label>Permissions<select id="docs-permission"><option value="ask">Ask before changes</option><option value="auto">Allow changes</option><option value="read-only">Read only</option></select></label><button type="submit" id="docs-send" class="primary">Send</button><button type="button" id="docs-cancel" class="quiet" hidden>Cancel</button></div></form>
        </section>
        <section id="docs-fields" aria-label="Mapped resume fields" hidden></section>
      </aside>
      <section class="docs-document" aria-label="Complete resume document"><div id="docs-toolbar"></div><div id="docs-scroll"><div id="docs-host"></div></div></section>
    </div>
    <dialog id="docs-history-dialog" aria-labelledby="docs-history-title"><header><h2 id="docs-history-title">Document versions</h2><button type="button" id="docs-history-close" class="quiet icon-button" aria-label="Close version history"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m6 6 12 12M18 6 6 18"/></svg></button></header><form id="docs-version-form"><label for="docs-version-name">Version name</label><input id="docs-version-name" required maxlength="200"><button class="primary" type="submit">Save version</button></form><div id="docs-version-list"></div><p id="docs-history-state" role="status"></p></dialog>`;

  function status(message, state = 'ok') { onStatus(message, state); }
  function fail(problem) {
    error = problem?.message || String(problem);
    if (!editor && openOptions) {
      reloadEditor = problem?.code === 'EDITOR_ASSETS_FAILED';
      $('#docs-loading').hidden = false;
      $('#docs-loading').setAttribute('role', 'alert');
      $('#docs-loading-message').textContent = reloadEditor
        ? 'The document editor files could not load. Reload the editor to try again. Your saved resume is unchanged.'
        : 'The document could not finish opening. Your saved resume is unchanged. Check your connection and try again.';
      $('#docs-loading .loading-paper').hidden = true;
      $('#docs-open-retry').hidden = false;
      $('#docs-open-retry').textContent = reloadEditor ? 'Reload editor' : 'Try opening again';
      status('Document could not open', 'error');
      return;
    }
    $('#docs-error').hidden = false;
    $('#docs-error p').textContent = `${error} Your document is still open. Keep this tab open or download the draft.`;
    status('Saving needs attention', 'error');
  }
  function clearError() { error = ''; $('#docs-error').hidden = true; }
  function active() { return Boolean(editor && resumeId === store.current().id); }
  function current() { return store.data.resumes.find(resume => resume.id === resumeId); }
  function invalidate() { proposed = null; $('#docs-proposal').hidden = true; request?.abort(); }
  function changed() {
    if (suppressChange || !active()) return;
    dirty = true; captured = null; draftRevision++;
    store.touch(); // Revoke proposals immediately, including pure formatting edits.
    invalidate(); status('Saving…', 'saving');
    clearTimeout(timer);
    timer = setTimeout(() => flush().catch(fail), 650);
  }
  async function project() {
    const next = await editor.inspect();
    const derived = deriveResume(current(), mapping, next);
    // The complete document can exceed the old field schema. Preserve it and
    // remove only unsafe fields from the AI projection.
    for (const field of derived.mapping.fields) {
      if (field.status !== 'mapped') continue;
      if ([...field.expectedText].length > store.limits.maxFieldChars || /[\u0000-\u0008\u000e-\u001f]/u.test(field.expectedText)) {
        field.status = 'unmapped'; field.reason = 'projection-limit'; derived.complete = false;
        const node = findNode(derived.resume, field.nodeId)?.node, before = findNode(current(), field.nodeId)?.node;
        if (node && before) node[field.field] = before[field.field];
      }
    }
    mapping = derived.mapping; inspection = next; projectionComplete = derived.complete;
    if (next.revision !== captured?.metadata?.revision || JSON.stringify(current().sections) !== JSON.stringify(derived.resume.sections)) {
      try { store.acceptDocumentProjection(derived.resume); onProjection(); }
      catch {
        derived.complete = false; projectionComplete = false;
        for (const field of mapping.fields) if (findNode(current(), field.nodeId)?.node?.[field.field] !== field.expectedText) { field.status = 'unmapped'; field.reason = 'projection-limit'; }
      }
    }
    $('#docs-analysis-state').textContent = derived.complete
      ? 'Checklist not complete: Coach can review mapped body content, but headers, footers and other document content may be missing. No whole-resume score is available.'
      : 'Checklist not complete: some document content cannot be mapped safely. No whole-resume score is available. Mapped fields remain editable; all content stays in Docs.';
    return derived;
  }
  async function snapshot() {
    if (!active()) throw new Error('Open the document before continuing.');
    if (editor.composing) throw new Error('Finish the current text composition first.');
    const next = await editor.inspect();
    if (captured && captured.metadata.revision === next.revision) return captured;
    await project();
    const value = await editor.capture();
    if (value.metadata.revision !== inspection.revision) throw new Error('The document changed during capture. Retry.');
    captured = { ...value, mappings: deepClone(mapping), derivedResume: deepClone(current()), metadata: { ...value.metadata, allowMultipage, coachMessages: messages, coachDraft } };
    return captured;
  }
  async function flush() {
    clearTimeout(timer);
    if (!active()) return;
    if (pending) { await pending; if (!dirty) return; }
    if (!dirty && !store.dirty) return;
    pending = (async () => {
      status('Saving…', 'saving');
      const epoch = draftRevision, id = resumeId;
      const value = await snapshot();
      value.metadata = { ...value.metadata, allowMultipage, coachMessages: deepClone(messages), coachDraft, returnToResume };
      value.metadata.resumeId = id;
      const nextRef = await documents.save({ documentId: ref?.documentId || migrationId, expectedRevision: ref?.revision || 0, snapshot: value, ...(ref ? {} : { legacyResume: originalResume }) });
      ref = nextRef;
      if (store.current().id !== id) throw new Error('The active resume changed during saving. Reopen this document to finish saving.');
      store.commitDocumentRef(nextRef);
      await store.saveNow();
      await documents.acknowledge(nextRef, store.data);
      dirty = draftRevision !== epoch;
      clearError(); status(dirty ? 'Saving…' : 'Saved', dirty ? 'saving' : 'ok');
      if (dirty) timer = setTimeout(() => flush().catch(fail), 650);
    })();
    try { await pending; } finally { pending = null; }
  }
  function renderFields() {
    const fields = mapping?.fields.filter(field => !field.hidden && field.expectedText.trim()) || [];
    $('#docs-fields').innerHTML = fields.map((field, index) => {
      const node = findNode(current(), field.nodeId)?.node;
      const label = [node?.organization || (node?.type === 'bullet' ? 'Bullet' : node?.type === 'personal' ? 'Personal information' : ''), field.field === 'text' ? '' : field.field].filter(Boolean).join(' · ') || 'Resume field';
      const fieldKey = `${field.nodeId}:${field.field}`, draft = fieldDrafts.get(fieldKey);
      return `<form class="docs-field" data-field-index="${index}"><label for="docs-field-${index}">${escape(label)}</label><textarea id="docs-field-${index}" rows="${field.field === 'text' ? 4 : 2}" maxlength="10000" ${field.status !== 'mapped' ? 'readonly aria-describedby="docs-unmapped-' + index + '"' : ''}>${escape(draft ?? field.expectedText)}</textarea>${field.status === 'mapped' ? '<button type="submit" class="secondary">Apply edit</button>' : `<p id="docs-unmapped-${index}">Edit this content in Docs; its mapping needs review.</p>`}</form>`;
    }).join('');
  }
  function renderMessages() {
    $('#docs-messages').innerHTML = messages.map(message => `<article class="docs-message ${message.role === 'user' ? 'is-user' : ''}" aria-label="${message.role === 'user' ? 'Your message' : 'AI response'}">${message.role === 'user' ? `<p>${escape(message.content)}</p>` : `<div class="coach-rich-text">${renderCoachRichText(message.content)}</div>`}${Array.isArray(message.appliedChanges) && message.appliedChanges.length ? `<section class="docs-applied" aria-label="Applied document changes"><h3>Changes applied</h3><details><summary>Compare ${message.appliedChanges.length === 1 ? 'change' : `${message.appliedChanges.length} changes`}</summary>${message.appliedChanges.map(change => `<div class="docs-change"><strong>${escape(change.field === 'text' ? 'Bullet' : change.field)}</strong><del>${escape(change.originalValue)}</del><p>${escape(change.value)}</p></div>`).join('')}</details></section>` : ''}</article>`).join('') || '<div class="docs-coach-welcome"><h2>Work on your resume</h2><p>Ask for feedback or a change to a mapped field.</p></div>';
    $('#docs-messages').scrollTop = $('#docs-messages').scrollHeight;
  }
  async function payload() {
    const value = await snapshot();
    return { data: await blob64(value.docx), sha256: await digest(value.docx), revision: value.metadata.revision };
  }
  async function applyCandidate(candidate, { authorize = () => true } = {}) {
    const currentInspection = await editor.inspect();
    if (!authorize()) throw new Error('The proposal or permissions changed. Request a fresh proposal.');
    const plan = planFieldChanges(current(), candidate, mapping, currentInspection);
    if (!plan.edits.length) return;
    suppressChange = true;
    let applied = false;
    try {
      const receipt = await editor.applyEdits(plan, { authorize });
      if (receipt?.success !== true) throw new Error('The document rejected this edit. No proposal was committed.');
      applied = true;
      const after = await editor.inspect();
      mapping = acceptFieldChanges(mapping, plan, after);
    } finally { suppressChange = false; if (applied) changed(); }
    await project(); await flush();
    renderFields();
  }
  function syncModeControls() {
    const native = active(), editing = native ? mode === 'docs' : document.body.classList.contains('document-editing');
    document.querySelector('#docs-mode-ai').setAttribute('aria-pressed', String(!native || mode === 'ai'));
    document.querySelector('#docs-mode-docs').setAttribute('aria-pressed', String(native && mode === 'docs'));
    const button = document.querySelector('#preview-edit'), label = editing ? 'Done editing' : 'Edit document';
    button.querySelector('span').textContent = label;
    button.setAttribute('aria-label', label);
    button.setAttribute('aria-pressed', String(editing));
    button.setAttribute('aria-controls', native ? 'docs-workspace' : 'preview');
  }
  async function switchMode(next) {
    if (!['ai', 'docs'].includes(next)) return;
    if (next === 'ai' && returnToResume && active()) return finishEditing();
    if (!active()) { if (next === 'ai') return; await open({ migrate: true }); }
    if (!active()) return;
    if (editor.composing) throw new Error('Finish the current text composition before switching editors.');
    await project();
    await editor.setMode(next === 'docs' ? 'editing' : 'viewing');
    mode = next;
    $('#docs-ai-panel').hidden = next !== 'ai';
    root.dataset.mode = mode;
    syncModeControls();
    if (next === 'ai') {
      renderFields();
      void loadCoachRichText().then(render => {
        renderCoachRichText = render;
        if (active() && mode === 'ai') renderMessages();
      }).catch(() => { /* Escaped text remains readable; entering Coach again retries formatting. */ });
    }
    window.dispatchEvent(new Event('resize'));
  }
  async function open({ migrate = false, source = null, textEditing = false } = {}) {
    if (opening) return opening;
    const controls = document.querySelectorAll('#preview-edit, #docs-mode-ai, #docs-mode-docs, #toggle-download');
    for (const control of controls) control.disabled = true;
    root.setAttribute('aria-busy', 'true');
    opening = (async () => {
      const resume = store.current();
      if (resumeId === resume.id && editor && JSON.stringify(resume.documentRef) === JSON.stringify(ref)) {
        root.hidden = false; document.body.classList.add('has-document');
        syncModeControls();
        return;
      }
      if (editor && dirty) throw new Error('Save or recover the open document before switching resumes.');
      if (!resume.documentRef && !migrate && !source) {
        openOptions = null;
        root.hidden = true; document.body.classList.remove('has-document');
        syncModeControls();
        return;
      }
      editor?.destroy(); editor = null; captured = null; mapping = null; inspection = null;
      resumeId = resume.id; ref = resume.documentRef; dirty = false; messages = []; coachDraft = ''; fieldDrafts.clear(); invalidate();
      originalResume = deepClone(resume); migrationId = uid('document'); returnToResume = textEditing; mode = 'docs';
      root.hidden = false; document.body.classList.add('has-document'); status('Opening document…', 'saving');
      openOptions = { migrate, source, textEditing };
      clearError();
      $('#docs-loading').hidden = false;
      $('#docs-loading').setAttribute('role', 'status');
      $('#docs-loading-message').textContent = 'Opening the complete document…';
      $('#docs-loading .loading-paper').hidden = false;
      $('#docs-open-retry').hidden = true;
      root.querySelector('.docs-layout').inert = true;
      root.querySelector('.docs-actions').inert = true;
      let saved;
      if (ref) {
        saved = await documents.load(ref);
        returnToResume = saved.metadata?.returnToResume === true;
        if (returnToResume) originalResume = (await documents.read('originals', ref.documentId))?.resume;
      }
      else if (source) saved = { docx: source };
      else {
        const response = await fetch('/api/docs/seed', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ resume }), signal: AbortSignal.timeout(45000) });
        if (!response.ok) { const problem = await response.json(); throw new Error(problem.error?.message || 'The original resume could not be copied into Docs.'); }
        saved = { docx: await response.blob() };
      }
      $('#docs-host').replaceChildren(); $('#docs-toolbar').replaceChildren();
      root.classList.toggle('is-text-session', returnToResume);
      editor = await createDocsEditor({ host: $('#docs-host'), toolbar: $('#docs-toolbar'), docx: saved.docx, textOnly: returnToResume, onChange: changed, onError: fail });
      inspection = await editor.inspect();
      mapping = saved.mappings || seedMappings(resume, inspection);
      messages = Array.isArray(saved.metadata?.coachMessages) ? saved.metadata.coachMessages : [];
      coachDraft = typeof saved.metadata?.coachDraft === 'string' ? saved.metadata.coachDraft : '';
      allowMultipage = saved.metadata?.allowMultipage === true;
      $('#docs-multipage').checked = allowMultipage; $('#docs-coach-input').value = coachDraft;
      renderMessages(); await project();
      if (!ref) { dirty = true; draftRevision++; await flush(); }
      else {
        captured = { ...saved, mappings: deepClone(mapping), derivedResume: deepClone(current()), metadata: { ...saved.metadata, revision: inspection.revision } };
        if (store.dirty) await store.saveNow();
        status('Saved');
      }
      const drafts = ref ? await documents.loadDrafts(ref.documentId) : [];
      $('#docs-recovery-drafts').hidden = !drafts.length;
      $('#docs-recovery-drafts').innerHTML = drafts.length ? `<p>A recoverable document draft is available. The saved document is open.</p>${drafts.map((_, index) => `<button type="button" class="secondary" data-recover-index="${index}">Download recovered draft ${index + 1}</button>`).join('')}` : '';
      $('#docs-recovery-drafts').onclick = event => { const button = event.target.closest('[data-recover-index]'); if (button) download(drafts[Number(button.dataset.recoverIndex)].snapshot.docx, 'recovered-resume.docx'); };
      await switchMode(mode);
      openOptions = null;
    })();
    try { await opening; } catch (problem) { fail(problem); throw problem; }
    finally {
      opening = null;
      root.removeAttribute('aria-busy');
      if (editor || root.hidden) $('#docs-loading').hidden = true;
      root.querySelector('.docs-layout').inert = !editor;
      root.querySelector('.docs-actions').inert = !editor;
      for (const control of controls) control.disabled = Boolean(openOptions && !editor && control.id !== 'preview-edit');
    }
  }
  async function editText() {
    if (active()) return switchMode(mode === 'docs' ? 'ai' : 'docs');
    return open({ migrate: true, textEditing: true });
  }
  async function finishEditing() {
    if (finishing) return finishing;
    finishing = exclusive(async () => {
      await flush();
      if (!originalResume || originalResume.documentRef) throw new Error('The original resume could not be loaded. Download your draft before closing.');
      status('Finishing edits…', 'saving');
      const original = { ...deepClone(current()), sections: deepClone(originalResume.sections) };
      delete original.documentRef; // Duplicates retain their own identity and metadata.
      const token = store.stateToken(), document = await payload();
      const result = await api('/api/docs/finish', { document, original });
      if (store.stateToken() !== token) throw new Error('The resume changed while finishing. Try again.');
      // Commit the return only after storage accepts it. A failure leaves the
      // complete, saved document open with its native undo history intact.
      await store.finishDocumentEdit(result.resume, original, ref);
      editor.destroy(); editor = null; resumeId = ''; ref = null; dirty = false; captured = null;
      returnToResume = false; clearError(); root.hidden = true;
      globalThis.document.body.classList.remove('has-document');
      syncModeControls(); onFinish(); status('Saved');
    });
    try { return await finishing; } finally { finishing = null; }
  }
  async function exportFile(format) {
    await flush();
    const capturedEpoch = draftRevision, value = await snapshot(), document = await payload();
    let blob;
    if (format === 'docx') {
      const pages = await editor.getPages();
      if (pages.count > 1 && !allowMultipage) throw new Error(`This document has ${pages.count} pages. Choose multipage exports or shorten it; nothing was truncated.`);
      blob = value.docx;
    } else {
      const response = await fetch('/api/docs/pdf', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ document, allowMultipage }) });
      if (!response.ok) { const failure = await response.json(); throw new Error(failure.error?.message || 'PDF could not be prepared.'); }
      blob = await response.blob();
    }
    if (capturedEpoch !== draftRevision) throw new Error('The document changed during export. Download the current revision again.');
    download(blob, `${current().title.replace(/[^a-z0-9]+/gi, '-').replace(/^-|-$/g, '') || 'resume'}.${format}`);
  }
  async function backup() { await flush(); return documents.backup(store.backup()); }
  async function restoreBackup(value) {
    await flush();
    const epoch = draftRevision, token = store.stateToken();
    const source = value?.kind === DOCUMENT_BACKUP_KIND ? value.library : value;
    await api('/api/validate-backup', { backup: source });
    const library = await documents.restoreBackup(value);
    if (draftRevision !== epoch || store.stateToken() !== token) throw new Error('The document changed during backup validation. Restore was cancelled; your changes are preserved.');
    await exclusive(async () => {
      if (draftRevision !== epoch || store.stateToken() !== token) throw new Error('The document changed during restore. Retry.');
      await store.restoreBackup(library);
      editor?.destroy(); editor = null; resumeId = ''; dirty = false;
      await open();
    });
  }
  async function duplicate(id = store.current().id, { target = null } = {}) {
    await flush();
    const original = store.data.resumes.find(resume => resume.id === id);
    if (!original?.documentRef) return null;
    const copy = deepClone(original);
    copy.documentRef = await documents.duplicate(original.documentRef);
    copy.id = uid('resume'); copy.baseResumeId = original.id; copy.title += ' — Copy'; copy.kind = original.kind === 'tailored' ? 'tailored' : 'copy'; copy.revision = 0;
    if (target) { copy.target = { ...copy.target, ...target }; copy.kind = 'tailored'; }
    const added = store.addResume(copy, { activate: false });
    await store.saveNow(); await documents.acknowledge(copy.documentRef);
    return added;
  }
  // After a resume is deleted: save the library first, then drop that resume's stored documents.
  async function discard(ref) {
    if (!ref) return;
    await store.saveNow();
    await documents.remove(ref.documentId, store.data);
  }
  async function showHistory() {
    await flush();
    $('#docs-history-dialog').showModal();
    await renderHistory(); $('#docs-version-name').focus();
  }
  async function exclusive(action) {
    if (editor?.composing) throw new Error('Finish the current text composition first.');
    root.inert = true;
    try { if (editor) await editor.setMode('viewing'); return await action(); }
    finally { root.inert = false; if (editor) await editor.setMode(mode === 'docs' ? 'editing' : 'viewing'); }
  }
  async function navigate(action) {
    if (opening) await opening;
    if (finishing) await finishing;
    return exclusive(async () => { await flush(); if (dirty) throw new Error('Finish saving before switching resumes.'); return action(); });
  }
  async function recoveryBackup() {
    const library = store.backup();
    if (active()) {
      const draftRef = await documents.save({ snapshot: await snapshot() });
      library.resumes.find(resume => resume.id === resumeId).documentRef = draftRef;
    }
    return documents.backup(library);
  }
  async function renderHistory() {
    const versions = await documents.versions(ref.documentId);
    $('#docs-version-list').innerHTML = versions.map(version => `<div class="docs-version"><span><strong>${escape(version.label)}</strong><time>${escape(new Date(version.createdAt).toLocaleString())}</time></span><button type="button" class="secondary" data-docs-version="${escape(version.id)}">Restore</button></div>`).join('') || '<p>No named document versions yet.</p>';
  }
  async function discoverDrafts() {
    try {
      const drafts = (await documents.loadDrafts()).filter(draft => draft.snapshot?.metadata?.resumeId || draft.snapshot?.derivedResume?.id);
      const panel = document.querySelector('#document-draft-recovery');
      panel.hidden = !drafts.length;
      panel.innerHTML = drafts.length ? `<p>Recoverable document drafts were kept after an interrupted or conflicting save.</p>${drafts.map((draft, index) => `<button type="button" class="secondary" data-draft="${index}">Download ${escape(draft.snapshot.derivedResume?.title || 'document draft')}</button>`).join('')}<button type="button" class="quiet" data-dismiss-drafts>Dismiss</button>` : '';
      panel.onclick = event => {
        const button = event.target.closest('[data-draft]');
        if (button) download(drafts[Number(button.dataset.draft)].snapshot.docx, 'recovered-document-draft.docx');
        if (event.target.closest('[data-dismiss-drafts]')) panel.hidden = true;
      };
    } catch { /* Active saves expose storage failures; legacy editing stays available. */ }
  }
  // Cache rendered first pages, never duplicate native bytes in library storage.
  const thumbnails = new Map(), thumbnailRequests = new Map();
  let thumbnailQueue = Promise.resolve();
  function thumbnail(id) {
    const reference = store.data.resumes.find(item => item.id === id)?.documentRef;
    if (!reference) return Promise.reject(new Error('This resume has no complete document.'));
    const key = JSON.stringify(reference);
    const currentReference = () => key === JSON.stringify(store.data.resumes.find(item => item.id === id)?.documentRef);
    if (thumbnails.has(key)) return Promise.resolve(thumbnails.get(key));
    if (thumbnailRequests.has(key)) return thumbnailRequests.get(key);
    const work = thumbnailQueue.catch(() => {}).then(async () => {
      if (!currentReference()) throw new Error('The document changed before its thumbnail opened.');
      const value = await documents.load(reference);
      const rendered = await api('/api/docs/render', { document: { data: await blob64(value.docx), sha256: await digest(value.docx), revision: value.metadata.revision }, image: true }, { signal: AbortSignal.timeout(90000) });
      if (!currentReference()) throw new Error('The document changed while its thumbnail opened.');
      if (!rendered.image?.startsWith('data:image/png;base64,') || !(rendered.width > 0) || !(rendered.height > 0) || !(rendered.pageCount > 0)) throw new Error('The document thumbnail is unavailable.');
      const image = new Image(); image.src = rendered.image; await image.decode();
      const canvas = document.createElement('canvas');
      canvas.width = Math.min(360, rendered.width); canvas.height = Math.round(canvas.width * rendered.height / rendered.width);
      canvas.getContext('2d').drawImage(image, 0, 0, rendered.width, rendered.height, 0, 0, canvas.width, canvas.height);
      if (!currentReference()) throw new Error('The document changed while its thumbnail opened.');
      const result = { src: canvas.toDataURL('image/png'), width: canvas.width, height: canvas.height, pageCount: rendered.pageCount };
      thumbnails.set(key, result);
      // ponytail: retain 20 small first-page images per tab; persisted caching is unnecessary for the local library.
      if (thumbnails.size > 20) thumbnails.delete(thumbnails.keys().next().value);
      return result;
    }).finally(() => thumbnailRequests.delete(key));
    thumbnailQueue = work;
    thumbnailRequests.set(key, work);
    return work;
  }
  async function previewResume(id) {
    await flush();
    const resume = store.data.resumes.find(item => item.id === id), token = JSON.stringify(resume?.documentRef);
    if (!resume?.documentRef) return;
    const value = await documents.load(resume.documentRef);
    if (token !== JSON.stringify(store.data.resumes.find(item => item.id === id)?.documentRef)) throw new Error('This resume changed before its preview opened. Try again.');
    const dialog = document.createElement('dialog'); dialog.className = 'docs-preview-dialog';
    dialog.setAttribute('aria-label', `Preview ${resume.title}`);
    dialog.innerHTML = `<header><h2>${escape(resume.title)}</h2><button type="button" class="quiet icon-button docs-preview-close" aria-label="Close document preview"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m6 6 12 12M18 6 6 18"/></svg></button></header><div class="docs-preview-toolbar" hidden></div><div class="docs-preview-scroll" aria-busy="true"><p class="docs-preview-loading" role="status">Opening preview…</p><div class="docs-preview-host"></div></div><footer><button type="button" class="primary docs-preview-zoom" disabled>Actual size</button></footer>`;
    const focus = document.activeElement, scroll = dialog.querySelector('.docs-preview-scroll'), host = dialog.querySelector('.docs-preview-host'), zoom = dialog.querySelector('.docs-preview-zoom');
    document.body.append(dialog); dialog.showModal();
    let view, fit = true, sizes, frame;
    const resize = () => {
      if (!view || !dialog.open || !sizes?.length) return;
      const style = getComputedStyle(scroll);
      const width = scroll.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight);
      const height = scroll.clientHeight - parseFloat(style.paddingTop) - parseFloat(style.paddingBottom);
      // Fit one complete page; retain every page in the native scroll surface.
      const scale = fit ? Math.min(1, width / Math.max(...sizes.map(size => size.width)), height / Math.max(...sizes.map(size => size.height))) : 1;
      view.instance.setZoom(Math.max(1, scale * 100));
      zoom.textContent = fit ? 'Actual size' : 'Fit page';
      zoom.setAttribute('aria-label', fit ? 'Show preview at actual size' : 'Fit preview page');
    };
    const observer = new ResizeObserver(() => { cancelAnimationFrame(frame); frame = requestAnimationFrame(resize); });
    dialog.querySelector('.docs-preview-close').onclick = () => dialog.close();
    zoom.onclick = () => { fit = !fit; resize(); scroll.scrollTo(0, 0); };
    dialog.addEventListener('close', () => { observer.disconnect(); cancelAnimationFrame(frame); view?.destroy(); view = null; dialog.remove(); if (focus?.isConnected) focus.focus(); }, { once: true });
    try {
      const opened = await createDocsEditor({ host, toolbar: dialog.querySelector('.docs-preview-toolbar'), docx: value.docx });
      if (!dialog.open) { opened.destroy(); return; }
      view = opened;
      await view.setMode('viewing');
      if (!dialog.open) return;
      await document.fonts.ready;
      sizes = (await view.getPages()).geometry;
      if (!dialog.open) return;
      resize(); observer.observe(scroll);
      zoom.disabled = false;
      scroll.setAttribute('aria-busy', 'false');
      dialog.querySelector('.docs-preview-loading').remove();
    } catch (problem) { if (!dialog.open) return; dialog.close(); throw problem; }
  }

  $('#docs-fields').addEventListener('input', event => {
    const form = event.target.closest('[data-field-index]'); if (!form) return;
    const fields = mapping.fields.filter(field => !field.hidden && field.expectedText.trim());
    const field = fields[Number(form.dataset.fieldIndex)]; fieldDrafts.set(`${field.nodeId}:${field.field}`, event.target.value);
  });
  $('#docs-fields').addEventListener('submit', async event => {
    event.preventDefault();
    const form = event.target, field = mapping.fields.filter(field => !field.hidden && field.expectedText.trim())[Number(form.dataset.fieldIndex)];
    try {
      const candidate = deepClone(current()); findNode(candidate, field.nodeId).node[field.field] = form.querySelector('textarea').value;
      await applyCandidate(candidate); fieldDrafts.delete(`${field.nodeId}:${field.field}`); renderFields();
    } catch (problem) { fail(problem); }
  });
  for (const tool of ['coach', 'fields']) $(`#docs-show-${tool}`).onclick = () => {
    $('#docs-coach').hidden = tool !== 'coach'; $('#docs-fields').hidden = tool !== 'fields';
    for (const other of ['coach', 'fields']) $(`#docs-show-${other}`).setAttribute('aria-pressed', String(tool === other));
  };
  for (const redo of [false, true]) $(`#docs-${redo ? 'redo' : 'undo'}`).onclick = () => historyStep(redo).catch(fail);
  async function historyStep(redo = false) { if (!active()) return; await editor[redo ? 'redo' : 'undo'](); changed(); await project(); await flush(); renderFields(); }
  $('#docs-retry').onclick = () => flush().catch(fail);
  $('#docs-open-retry').onclick = () => reloadEditor ? location.reload() : open(openOptions || {}).catch(fail);
  $('#docs-recover').onclick = async () => { try { download(await editor.exportDocx(), 'resume-unsaved-draft.docx'); } catch (problem) { fail(problem); } };
  $('#docs-save-copy').onclick = async () => {
    try {
      const value = await snapshot(); const nextRef = await documents.save({ snapshot: value });
      const copy = deepClone(current()); copy.id = uid('resume'); copy.documentRef = nextRef; copy.title += ' — Recovered draft'; copy.kind = 'copy'; copy.revision = 0;
      const latest = new ResumeStore(store.canonicalTemplate, store.blankTemplate, store.storage, { limits: store.limits, locks: store.locks });
      latest.addResume(copy, { activate: false }); await latest.saveNow(); await documents.acknowledge(nextRef);
      notify('Your draft was saved as a separate resume. Reload to open the recovered copy; this draft remains here.', 'ok');
    } catch (problem) { fail(problem); }
  };
  $('#docs-multipage').onchange = () => { allowMultipage = $('#docs-multipage').checked; dirty = true; draftRevision++; flush().catch(fail); };
  $('#docs-history').onclick = () => showHistory().catch(fail);
  $('#docs-history-close').onclick = () => $('#docs-history-dialog').close();
  $('#docs-history-dialog').addEventListener('close', () => $('#docs-history').focus());
  $('#docs-version-form').onsubmit = async event => { event.preventDefault(); try { await flush(); await documents.saveVersion(ref, $('#docs-version-name').value); $('#docs-version-name').value = ''; await renderHistory(); $('#docs-history-state').textContent = 'Version saved.'; } catch (problem) { $('#docs-history-state').textContent = problem.message; } };
  $('#docs-version-list').onclick = async event => {
    const button = event.target.closest('[data-docs-version]'); if (!button) return;
    try {
      await flush(); const epoch = draftRevision, token = store.stateToken();
      await exclusive(async () => {
        if (epoch !== draftRevision || token !== store.stateToken()) throw new Error('The document changed before restoring. Retry.');
        const version = (await documents.versions(ref.documentId)).find(item => item.id === button.dataset.docsVersion);
        await documents.saveVersion(ref, 'Before restore');
        const previous = deepClone(current().documentRef);
        ref = await documents.restoreVersion({ schemaVersion: 1, documentId: ref.documentId, revision: version.revision }, ref.revision);
        try { store.commitDocumentRef(ref); await store.saveNow(); await documents.acknowledge(ref, store.data); }
        catch (problem) { store.commitDocumentRef(previous); dirty = true; throw problem; }
        editor.destroy(); editor = null; resumeId = ''; dirty = false; $('#docs-history-dialog').close(); await open();
      });
    } catch (problem) { $('#docs-history-state').textContent = problem.message; }
  };
  $('#docs-open').onclick = () => $('#docs-file').click();
  $('#docs-file').onchange = async () => {
    const file = $('#docs-file').files[0]; if (!file) return;
    try {
      if (!/\.docx$/i.test(file.name) || !file.size || file.size > 15 * 1024 * 1024) throw new Error('Choose a DOCX file up to 15 MB.');
      await flush();
      let resume;
      try { resume = (await api('/api/import', { filename: file.name, contentBase64: await blob64(file), mime: DOCX })).resume; } catch { resume = deepClone(store.blankTemplate); }
      resume.id = uid('resume'); resume.title = file.name.replace(/\.docx$/i, ''); resume.revision = 0;
      await navigate(async () => { store.addResume(resume); await open({ source: new Blob([file], { type: DOCX }) }); onProjection(); });
    } catch (problem) { fail(problem); } finally { $('#docs-file').value = ''; }
  };
  $('#docs-coach-input').oninput = () => { coachDraft = $('#docs-coach-input').value; dirty = true; draftRevision++; status('Saving…', 'saving'); clearTimeout(timer); timer = setTimeout(() => flush().catch(fail), 650); };
  $('#docs-permission').onchange = () => { proposed = null; $('#docs-proposal').hidden = true; request?.abort(); };
  $('#docs-cancel').onclick = () => request?.abort();
  $('#docs-coach-form').onsubmit = async event => {
    event.preventDefault();
    if (request || !$('#docs-coach-input').value.trim()) return;
    const controller = new AbortController(); request = controller;
    const text = $('#docs-coach-input').value.trim(), epoch = draftRevision, permission = $('#docs-permission').value;
    const pendingMessages = [...messages, { role: 'user', content: text }];
    $('#docs-send').disabled = true; $('#docs-cancel').hidden = false;
    try {
      const document = await payload();
      const result = await api('/api/docs/coach', { document, resume: current(), mappings: mapping, messages: pendingMessages.slice(-8), permission, allowMultipage }, { signal: controller.signal });
      if (controller.signal.aborted || draftRevision !== epoch || permission !== $('#docs-permission').value) throw new Error('The document or permissions changed. Your message is retained; send it again.');
      messages = [...pendingMessages, { role: 'assistant', content: result.reply }]; coachDraft = ''; $('#docs-coach-input').value = ''; renderMessages();
      proposed = result.proposal ? { ...result.proposal, epoch, document } : null;
      if (proposed) {
        $('#docs-proposal').hidden = false;
        $('#docs-proposal').innerHTML = '<h3>Review changes</h3>' + proposed.changes.map(change => `<div class="docs-change"><strong>${escape(change.field === 'text' ? 'Bullet' : change.field)}</strong><del>${escape(change.originalValue)}</del><p>${escape(change.value)}</p></div>`).join('') + '<button type="button" id="docs-apply-proposal" class="primary">Apply changes</button>';
        $('#docs-apply-proposal').onclick = () => applyProposal().catch(fail);
        if (permission === 'auto') await applyProposal();
      }
      dirty = true; await flush();
    } catch (problem) { if (problem.name !== 'AbortError') fail(problem); }
    finally { if (request === controller) request = null; $('#docs-send').disabled = false; $('#docs-cancel').hidden = true; }
  };
  async function applyProposal() {
    if (!proposed || $('#docs-permission').value === 'read-only') throw new Error('Coach cannot apply this proposal.');
    const proposal = proposed, permission = $('#docs-permission').value;
    const valid = () => proposed === proposal && draftRevision === proposal.epoch && $('#docs-permission').value === permission && permission !== 'read-only';
    if (!valid()) throw new Error('This proposal is stale. Request a fresh one.');
    const result = await api('/api/docs/validate', { document: await payload(), resume: current(), mappings: mapping, proposal: Object.fromEntries(Object.entries(proposal).filter(([key]) => !['epoch', 'document'].includes(key))), permission, allowMultipage });
    if (!valid()) throw new Error('The document or permissions changed during validation.');
    await applyCandidate(result.candidate, { authorize: valid });
    const last = messages.at(-1);
    if (last?.role === 'assistant') {
      last.appliedChanges = proposal.changes.map(change => ({ field: change.field, originalValue: change.originalValue, value: change.value }));
    }
    renderMessages(); dirty = true; await flush();
  }
  window.addEventListener('beforeunload', event => { if (dirty || pending || fieldDrafts.size || error) { event.preventDefault(); event.returnValue = ''; } });
  return { documents, active, open, editText, switchMode, flush, navigate, exportFile, backup, recoveryBackup, restoreBackup, duplicate, discard, showHistory, historyStep, snapshot, payload, applyCandidate, discoverDrafts, previewResume, thumbnail,
    get dirty() { return dirty || Boolean(pending); }, get error() { return error; }, get editor() { return editor; }, get mapping() { return mapping; }, get inspection() { return inspection; },
    reportError: fail,
  };
}
