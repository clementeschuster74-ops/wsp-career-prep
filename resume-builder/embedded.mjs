const parentOrigin = document.referrer ? new URL(document.referrer).origin : null;
const allowedOrigins = new Set([location.origin, 'http://127.0.0.1:5188', 'null']);
const targetOrigin = parentOrigin && parentOrigin !== 'null' ? parentOrigin : '*';
let ready = false;
let pendingNavigation = null;
let observedView = 'resume';
const currentView = () => document.body.dataset.appSection === 'crm' ? 'networking' : 'resume';
function navigate() {
  if (ready && pendingNavigation) window.dispatchEvent(new CustomEvent('wsp-resume-navigate', { detail: pendingNavigation }));
}
window.addEventListener('wsp-resume-view', event => {
  const result = event.detail;
  if (!pendingNavigation || result?.requestId !== pendingNavigation.requestId) return;
  pendingNavigation = null;
  observedView = result.view;
  if (parent !== window) parent.postMessage({ type: 'wsp-resume-view', ...result }, targetOrigin);
});
function applyTheme(theme) {
  if (theme === 'dark' || theme === 'light') document.documentElement.dataset.wspTheme = theme;
}
// The shell passes ?theme=; a direct open follows the shell's saved theme (same origin), then the system.
const savedTheme = () => { try { return localStorage.getItem('theme'); } catch { return null; } };
applyTheme(new URL(location.href).searchParams.get('theme') || savedTheme() || (matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light'));

// Live voice is removed (embedded.css hides its button); keep its panel hidden with it.
const voicePanel = document.getElementById('coach-live-session');
const voiceControls = document.querySelector('.voice-live-controls');
document.querySelector('.coach-composer').before(voicePanel);
document.getElementById('coach-orb-toggle').hidden = true;
document.getElementById('coach-live-label').setAttribute('role', 'status');
const synchronizeVoiceMode = () => {
  const hidden = voiceControls.hidden;
  if (voicePanel.hidden !== hidden) voicePanel.hidden = hidden;
};
const voiceModeObserver = new MutationObserver(synchronizeVoiceMode);
voiceModeObserver.observe(voiceControls, { attributes: true, attributeFilter: ['hidden'] });
voiceModeObserver.observe(voicePanel, { attributes: true, attributeFilter: ['hidden'] });
synchronizeVoiceMode();

window.addEventListener('message', event => {
  if (event.source !== parent || !allowedOrigins.has(event.origin) || (parentOrigin && event.origin !== parentOrigin)) return;
  if (event.data?.type === 'wsp-theme') applyTheme(event.data.theme);
  if (event.data?.type === 'wsp-workspace-active' && event.data.active === false) window.dispatchEvent(new Event('wsp-workspace-inactive'));
  if (event.data?.type === 'wsp-resume-navigate' && ['resume', 'networking'].includes(event.data.view) && Number.isSafeInteger(event.data.requestId)) {
    pendingNavigation = { view: event.data.view, requestId: event.data.requestId };
    navigate();
  }
});
function startupReady() {
  if (ready || document.getElementById('app-shell').inert) return;
  ready = true;
  observedView = currentView();
  if (parent !== window) parent.postMessage({ type: 'wsp-resume-ready' }, targetOrigin);
  navigate();
}
new MutationObserver(startupReady).observe(document.getElementById('app-shell'), { attributes: true, attributeFilter: ['inert'] });
new MutationObserver(() => {
  const view = currentView();
  if (ready && !pendingNavigation && view !== observedView && parent !== window) parent.postMessage({ type: 'wsp-resume-view', view }, targetOrigin);
  observedView = view;
}).observe(document.body, { attributes: true, attributeFilter: ['data-app-section'] });
startupReady();

// Preserve the original recovery flow, use the shell's wording, and tell the shell at once.
const message = document.getElementById('startup-message');
new MutationObserver(() => {
  if (!message || message.hidden) return;
  message.textContent = location.protocol === 'https:'
    ? 'The editor did not finish opening. Try again. Your saved work is unchanged.'
    : 'Open “Start WSP Workspace.command” in the interview folder, then try again. Your saved resumes remain on this computer.';
  if (parent !== window) parent.postMessage({ type: 'wsp-resume-failed' }, targetOrigin);
}).observe(document.getElementById('startup-recovery'), { attributes: true, attributeFilter: ['hidden'] });

// Fetch the document editor's two large modules before "Edit document" is pressed: on pointer or
// keyboard intent, or once the browser is idle after a resume opens (unless the user saves data).
// modulepreload shares the module map with docs-editor.mjs's import, so nothing downloads twice and
// nothing runs early.
let superdocPrefetched = false;
const prefetchSuperdoc = () => {
  if (superdocPrefetched) return;
  superdocPrefetched = true;
  for (const path of ['superdoc.js', 'engine/docx-engine.es.js']) {
    document.head.append(Object.assign(document.createElement('link'), { rel: 'modulepreload', href: new URL(`assets/superdoc/${path}`, import.meta.url).href }));
  }
};
const editDocument = document.getElementById('preview-edit');
editDocument.addEventListener('pointerenter', prefetchSuperdoc, { once: true });
editDocument.addEventListener('focus', prefetchSuperdoc, { once: true });
const appShell = document.getElementById('app-shell'), library = document.getElementById('resume-library-dialog');
const prefetchWhenIdle = () => {
  if (superdocPrefetched || navigator.connection?.saveData || appShell.inert || library.open) return;
  idleWatch.disconnect();
  (window.requestIdleCallback || setTimeout)(prefetchSuperdoc);
};
const idleWatch = new MutationObserver(prefetchWhenIdle);
idleWatch.observe(library, { attributes: true, attributeFilter: ['open'] });
idleWatch.observe(appShell, { attributes: true, attributeFilter: ['inert'] });
prefetchWhenIdle();
