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

// Editor rows keep two controls on the title line, "…" and the disclosure chevron (embedded.css), so
// the title gets the row's width. Rename, Show/Hide and a bullet's Rewrite with AI and Copy move
// into "…" as named menu items (a bullet's Edit repeats opening the row). Upstream re-renders rows,
// so this re-runs on every editor change, and focus it sends to a moved item (after Rename or
// Show/Hide) lands on that row's "…" instead of a closed menu. Opening a menu focuses its first
// enabled item, which is therefore never Delete (check-editor-actions.mjs).
const editorSections = document.getElementById('editor-sections');
new MutationObserver(() => {
  for (const row of editorSections.querySelectorAll('[data-selection-node]:has(> .item-actions > :is(.section-rename, .item-visibility), > .bullet-quick-actions > :not([data-action="edit-bullet"]))')) {
    const items = row.querySelectorAll(':scope > .item-actions > :is(.section-rename, .item-visibility), :scope > .bullet-quick-actions > :not([data-action="edit-bullet"])');
    for (const item of items) item.classList.replace('icon-button', 'compact');
    const menu = row.querySelector(':scope > .item-actions > .item-action-menu');
    menu.prepend(...items);
    menu.prepend(...menu.querySelectorAll(':scope > .bullet-quick-ai')); // Rewrite with AI leads.
  }
  for (const item of editorSections.querySelectorAll('.item-action-menu > .compact[title]:not(.bullet-quick-ai, :has(> .menu-label))')) {
    const name = document.createElement('span'); // The menu shows the action's name; upstream's copy feedback rewrites it.
    name.className = 'menu-label';
    name.textContent = item.title;
    item.append(name);
  }
}).observe(editorSections, { childList: true, subtree: true });
const focusElement = HTMLElement.prototype.focus;
HTMLElement.prototype.focus = function (options) {
  const menu = this.closest('#editor-sections .item-action-menu:not(:popover-open)');
  focusElement.call(menu ? menu.previousElementSibling : this, options);
};

// Library: Find jobs sits at the end of the tab row (embedded.css), and each card's Duplicate moves
// into its "…" menu as the first item, so a card shows Tailor for job and "…" and its menu opens on
// Duplicate, never Delete. Upstream's grid click handler serves the moved items; cards re-render on
// every library change.
document.querySelector('.resume-library-tabs').after(document.getElementById('resume-library-jobs'));
const libraryGrid = document.getElementById('resume-library-grid');
new MutationObserver(() => {
  for (const copy of libraryGrid.querySelectorAll('.library-card-actions > [data-library-action="copy"]')) {
    const label = document.createElement('strong'); // The menu's item anatomy.
    label.append(copy.querySelector('svg'), copy.textContent);
    copy.replaceChildren(label);
    copy.parentElement.querySelector('.library-action-menu').prepend(copy);
  }
}).observe(libraryGrid, { childList: true });

// Edit document opens at 100%, wider than a phone; there the page uses SuperDoc's own fit-width mode
// (it follows resizes until a zoom is picked). Its Vue app is the embed's only handle on the editor.
const docsWorkspace = document.getElementById('docs-workspace');
new MutationObserver(() => {
  if (docsWorkspace.hasAttribute('aria-busy') || innerWidth >= 768) return;
  document.querySelector('#docs-host > div')?.__vue_app__?.config.globalProperties.$superdoc?.setZoomMode('fit-width');
}).observe(docsWorkspace, { attributes: true, attributeFilter: ['aria-busy'] });

// Opening Download switches upstream to preview-only, collapsing the editor or Review pane beside
// the paper. Where the paper already shows beside it, the pane comes back in the same task, so the
// collapse is never painted: upstream's resize handler re-applies body[data-workspace-mode].
const download = document.getElementById('toggle-download');
let modeBeforeDownload = null;
document.addEventListener('click', ({ target }) => {
  const twoPanes = !document.querySelector('.preview-pane').classList.contains('is-measurement-only');
  modeBeforeDownload = download.contains(target) && twoPanes ? document.body.dataset.workspaceMode : null;
}, true);
document.addEventListener('click', () => {
  const mode = modeBeforeDownload;
  modeBeforeDownload = null;
  if (!mode || mode === 'preview' || download.getAttribute('aria-expanded') !== 'true') return;
  document.body.dataset.workspaceMode = mode;
  dispatchEvent(new Event('resize'));
});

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

// Networking page chrome (styled in embedded.css). The CRM renders into #crm-workspace after this
// module runs, so wait for its markup, then add the page title once and move the persistent add
// button into it. Generated content is only marked (Today), never moved or rewritten.
const crm = document.getElementById('crm-workspace');
const sizeToWindow = () => {
  let width = innerWidth;
  try { width = parent.innerWidth; } catch {} // The outer gutter follows the window, not the iframe.
  document.documentElement.style.setProperty('--wsp-window', `${width}px`); // Library and Networking gutters.
  crm.toggleAttribute('data-phone', width <= 700);
};
addEventListener('resize', sizeToWindow);
sizeToWindow();
function mountNetworking() {
  const topbar = crm.querySelector(':scope > .crm-topbar');
  if (!topbar) return;
  const header = document.createElement('header');
  header.className = 'networking-header';
  header.innerHTML = '<h1><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><path d="M16 3.128a4 4 0 0 1 0 7.744"/><path d="M22 21v-2a4 4 0 0 0-3-3.87"/><circle cx="9" cy="7" r="4"/></svg>Networking</h1>';
  header.append(crm.querySelector('#crm-add'));
  topbar.before(header);
  // crm.mjs focuses its visually hidden #crm-heading after view changes, clears and the skip link.
  // Mouse users keep that (no ring, the view name is still announced); keyboard users move to
  // something visible: the tab that was pressed, the records, or the page title. When this frame
  // starts, the outer sidebar's focus ring tells how the user arrived; the listeners on both
  // windows keep that current after that, and come off when this document unloads.
  const title = header.querySelector('h1');
  title.tabIndex = -1;
  let byPointer = true;
  try { byPointer = !parent.document.activeElement?.matches(':focus-visible'); } catch {}
  const listening = new AbortController(), { signal } = listening;
  const track = target => {
    target.addEventListener('pointerdown', () => { byPointer = true; }, { capture: true, signal });
    target.addEventListener('keydown', () => { byPointer = false; }, { capture: true, signal });
  };
  track(window);
  try { if (parent !== window) track(parent); } catch {}
  addEventListener('pagehide', () => listening.abort());
  crm.addEventListener('focusin', ({ target, relatedTarget: from }) => {
    if (target.id !== 'crm-heading' || byPointer) return;
    const next = from?.matches('[data-crm-view]') ? from : from?.matches('.skip-link') ? crm.querySelector('#crm-results') : title;
    next.focus({ preventScroll: true });
  });
  // One sliding underline for the view tabs (DESIGN.md, The sliding indicator): it slides when the
  // current tab changes and snaps when it first shows or the layout resizes.
  const nav = topbar.querySelector('.crm-nav');
  let placed = false;
  const place = slide => {
    const tab = nav.querySelector('[aria-current]');
    if (!tab?.offsetWidth) { placed = false; return; }
    nav.dataset.indicator = slide && placed ? 'slide' : 'snap';
    nav.style.setProperty('--x', `${tab.offsetLeft}px`);
    nav.style.setProperty('--w', `${tab.offsetWidth}px`);
    placed = true;
  };
  new MutationObserver(() => place(true)).observe(nav, { subtree: true, attributeFilter: ['aria-current'] });
  new ResizeObserver(() => place(false)).observe(nav);
  return true;
}
new MutationObserver((_, observer) => {
  if (!crm.querySelector('.networking-header') && mountNetworking()) observer.observe(crm, { childList: true, subtree: true });
  for (const node of crm.querySelectorAll('.crm-record-due, .crm-task small, .crm-task-date')) node.classList.toggle('is-today', node.textContent.startsWith('Today'));
}).observe(crm, { childList: true });
