// The local owner credential is only a gateway quota bypass, never a provider credential.
const nativeFetch = window.fetch.bind(window)
window.fetch = (input, options) => {
  const url = new URL(input instanceof Request ? input.url : input, location.href)
  const method = options?.method ?? (input instanceof Request ? input.method : 'GET')
  if (
    url.origin === location.origin &&
    method.toUpperCase() === 'POST' &&
    /^\/api\/(?:coach|coach-run\/(?:start|step)|docs\/coach|chat-title|quality-review|tailor|proposals|intake-proposals|ai\/connection|import|job-watch|voice\/transcribe)$/.test(
      url.pathname,
    )
  ) {
    try {
      const key = localStorage.getItem('wsp-owner-key')
      if (key) {
        const headers = new Headers(
          options?.headers ?? (input instanceof Request ? input.headers : undefined),
        )
        headers.set('X-WSP-Owner', key)
        options = { ...options, headers, redirect: 'error' }
      }
    } catch {
      /* Ordinary access still works when local storage is blocked. */
    }
  }
  return nativeFetch(input, options)
}

// Until this module is opened the app keeps its frame unseen and inert (the app starts it in the
// background, src/lib/warmModules), but focus taken in here would still take the keyboard from the
// page the student is using, and app.js opens and focuses the library as it starts. So while the
// frame is closed nothing in here takes focus, and a dialog, which takes it as it opens, hands it
// straight back to where it was. What asked for focus last gets it when the frame is first opened,
// as it would have had the module started then.
const closed = () => window.frameElement?.closest('[inert]')
const focus = HTMLElement.prototype.focus
let wantsFocus = null
HTMLElement.prototype.focus = function (...args) {
  if (closed()) wantsFocus = this
  else focus.apply(this, args)
}
const showModal = HTMLDialogElement.prototype.showModal
HTMLDialogElement.prototype.showModal = function () {
  const held = closed() && parent.document.activeElement
  showModal.call(this)
  if (!held) return
  if (held === parent.document.body) window.frameElement.blur()
  else held.focus({ preventScroll: true })
}

// The Resume rail opens at 456px (app.js's default is 380px), so section titles keep one line beside
// their row actions and a long Role ("Investment Banking Summer Analyst, Industrials Group") fits. This runs before app.js reads the layout; a width the student
// already has (dragged or saved) stays theirs.
try {
  const layoutKey = 'ai-resume-builder:layout:v1'
  const layout = JSON.parse(localStorage.getItem(layoutKey) || 'null')
  if (!Number.isFinite(layout?.editor))
    localStorage.setItem(layoutKey, JSON.stringify({ ...layout, editor: 456 }))
} catch {
  /* Layout preferences are optional. */
}

// The score rings' gradient (Wall Street Prep's, as on Home's weekly goal ring): one definition for
// every ring app.js draws. The rule lives here because a url(#…) in a stylesheet file points at that
// file in some browsers, not at this page. The ring is turned a quarter, so x runs bottom to top.
document.body.insertAdjacentHTML(
  'beforeend',
  `<svg width="0" height="0" aria-hidden="true" style="position:absolute"><defs><linearGradient id="wsp-ring" gradientUnits="userSpaceOnUse" x1="37" y1="20" x2="3" y2="20"><stop offset="0" style="stop-color:var(--color-wsp-from)"/><stop offset="0.55" style="stop-color:var(--color-wsp-via)"/><stop offset="1" style="stop-color:var(--color-wsp-to)"/></linearGradient></defs></svg><style>.score-progress,[data-tone] .score-progress{stroke:url(#wsp-ring)}</style>`,
)

// Your resumes: every card shows its Resume score. app.js remembers a score only once a resume has
// been opened, so the cards it leaves bare are scored here, one at a time, by the same check
// (/api/analyze, no AI) and remembered under app.js's own key for that version of the resume. An
// imported resume is scored against its original file, which only an open resume has: it waits.
const libraryGrid = document.getElementById('resume-library-grid')
let scoringLibrary = false
let scoreLibraryAgain = false
// app.js's own rule (scorable): a resume with nothing beyond contact details shows no score, open or not
const hasText = (value) =>
  typeof value === 'string'
    ? Boolean(value.trim()) && !/^[_`]{3,}$/.test(value.replace(/\s/g, ''))
    : Array.isArray(value)
      ? value.some(hasText)
      : Boolean(value) &&
        typeof value === 'object' &&
        Object.entries(value).some(
          ([key, item]) => !['id', 'type', 'label'].includes(key) && hasText(item),
        )
const scorable = (resume) =>
  (resume.sections || []).some(
    (section) => section.type !== 'personal' && !section.hidden && hasText(section.entries),
  )
const unscored = new Set() // versions the check gave no score for: asked once, not on every redraw
async function scoreLibrary() {
  // The list was redrawn mid-run: go over the new cards once this run ends
  if (scoringLibrary) return void (scoreLibraryAgain = true)
  scoringLibrary = true
  try {
    const { resumes = [] } =
      JSON.parse(localStorage.getItem('ai-resume-builder:team-demo:v1')) ?? {}
    for (const card of libraryGrid.querySelectorAll('[data-library-open]')) {
      const resume = resumes.find((item) => item.id === card.dataset.libraryOpen)
      if (
        card.querySelector('.library-score') ||
        !resume ||
        resume.documentRef ||
        resume.source?.sha256 ||
        !scorable(resume) ||
        unscored.has(`${resume.id} ${resume.revision} ${resume.updatedAt}`)
      )
        continue
      // A list redrawn while its cards were being scored comes round again: the score this version
      // already has is drawn, never asked for twice.
      const kept = (JSON.parse(localStorage.getItem('wsp-resume-scores:v1')) ?? {})[resume.id]
      let score =
        kept?.revision === resume.revision && kept.updatedAt === resume.updatedAt
          ? kept.score
          : null
      if (!Number.isInteger(score)) {
        const response = await fetch('/api/analyze', {
          method: 'POST',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({ resume, sourceText: '' }),
        })
        // The service is busy or down: stop. One resume it refuses must not hold up the rest.
        if (response.status === 429 || response.status >= 500) return
        score = response.ok ? (await response.json()).ats?.score : null
        if (!Number.isInteger(score)) {
          unscored.add(`${resume.id} ${resume.revision} ${resume.updatedAt}`)
          continue
        }
        const scores = JSON.parse(localStorage.getItem('wsp-resume-scores:v1')) ?? {}
        scores[resume.id] = { score, revision: resume.revision, updatedAt: resume.updatedAt }
        localStorage.setItem('wsp-resume-scores:v1', JSON.stringify(scores))
      }
      if (!card.isConnected) continue
      const badge = Object.assign(document.createElement('span'), {
        className: 'library-score',
        textContent: score,
      })
      badge.dataset.band = score >= 80 ? 'nailed' : score >= 60 ? 'almost' : 'shaky'
      badge.setAttribute('aria-hidden', 'true')
      card.querySelector('.resume-library-card-copy').before(badge)
      card.setAttribute(
        'aria-label',
        `${card.getAttribute('aria-label')}. Resume score ${score} of 100`,
      )
    }
  } catch {
    /* The badge is optional; the list works without it. */
  } finally {
    scoringLibrary = false
  }
  if (scoreLibraryAgain) {
    scoreLibraryAgain = false
    scoreLibrary()
  }
}
if (libraryGrid) {
  new MutationObserver(scoreLibrary).observe(libraryGrid, { childList: true })
  scoreLibrary()
}

// The app frames this page from its own origin only (the gateway sends frame-ancestors 'self'), so
// messages are taken from, and sent to, that origin alone.
const targetOrigin = location.origin
let ready = false
let pendingNavigation = null
let observedView = 'resume'
const currentView = () => (document.body.dataset.appSection === 'crm' ? 'networking' : 'resume')
function navigate() {
  if (ready && pendingNavigation)
    window.dispatchEvent(new CustomEvent('wsp-resume-navigate', { detail: pendingNavigation }))
}
window.addEventListener('wsp-resume-view', (event) => {
  const result = event.detail
  if (!pendingNavigation || result?.requestId !== pendingNavigation.requestId) return
  pendingNavigation = null
  observedView = result.view
  if (parent !== window) parent.postMessage({ type: 'wsp-resume-view', ...result }, targetOrigin)
})
function applyTheme(theme) {
  if (theme === 'dark' || theme === 'light') document.documentElement.dataset.wspTheme = theme
}
// The shell passes ?theme=; a direct open follows the shell's saved theme (same origin), then the system.
const savedTheme = () => {
  try {
    return localStorage.getItem('theme')
  } catch {
    return null
  }
}
applyTheme(
  new URL(location.href).searchParams.get('theme') ||
    savedTheme() ||
    (matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light'),
)

// Voice is the AI Coach's (wsp-voice.mjs), laid out like it: Dictate, then Voice; the orb above the
// composer only while voice is on, with no hide toggle; and no orb colors in Coach settings.
const voicePanel = document.getElementById('coach-live-session')
const voiceControls = document.querySelector('.voice-live-controls')
document.querySelector('.coach-composer').before(voicePanel)
document.getElementById('coach-mic').after(document.getElementById('coach-live'))
document.getElementById('coach-orb-toggle').hidden = true
document.querySelector('#coach-options > summary').title = 'Bullet length and focus'
document.getElementById('coach-live-label').setAttribute('role', 'status')
const synchronizeVoiceMode = () => {
  const hidden = voiceControls.hidden
  if (voicePanel.hidden !== hidden) voicePanel.hidden = hidden
}
const voiceModeObserver = new MutationObserver(synchronizeVoiceMode)
voiceModeObserver.observe(voiceControls, { attributes: true, attributeFilter: ['hidden'] })
voiceModeObserver.observe(voicePanel, { attributes: true, attributeFilter: ['hidden'] })
synchronizeVoiceMode()

window.addEventListener('message', (event) => {
  if (event.source !== parent || event.origin !== location.origin) return
  if (event.data?.type === 'wsp-theme') applyTheme(event.data.theme)
  if (event.data?.type === 'wsp-workspace-active' && event.data.active === false)
    window.dispatchEvent(new Event('wsp-workspace-inactive'))
  if (event.data?.type === 'wsp-workspace-active' && event.data.active && !closed()) {
    wantsFocus?.focus({ preventScroll: true })
    wantsFocus = null
  }
  if (
    event.data?.type === 'wsp-resume-navigate' &&
    ['resume', 'networking'].includes(event.data.view) &&
    Number.isSafeInteger(event.data.requestId)
  ) {
    pendingNavigation = { view: event.data.view, requestId: event.data.requestId }
    navigate()
  }
})
function startupReady() {
  if (ready || document.getElementById('app-shell').inert) return
  ready = true
  observedView = currentView()
  if (parent !== window) parent.postMessage({ type: 'wsp-resume-ready' }, targetOrigin)
  navigate()
}
new MutationObserver(startupReady).observe(document.getElementById('app-shell'), {
  attributes: true,
  attributeFilter: ['inert'],
})
new MutationObserver(() => {
  const view = currentView()
  if (ready && !pendingNavigation && view !== observedView && parent !== window)
    parent.postMessage({ type: 'wsp-resume-view', view }, targetOrigin)
  observedView = view
}).observe(document.body, { attributes: true, attributeFilter: ['data-app-section'] })
startupReady()

// Opening an item menu focuses its first enabled action. When that is Delete (the Default resume's
// card, a section whose only action is Delete), focus stays on the More button instead, so one
// Enter can't start a deletion; Tab still moves into the menu.
let openingMenu = null
document.addEventListener(
  'beforetoggle',
  ({ target, newState }) => {
    if (newState !== 'open' || !target.matches?.('.item-action-menu')) return
    openingMenu = target
    queueMicrotask(() => {
      openingMenu = null
    }) // Runs after the opening click's own focus call.
  },
  true,
)
document.addEventListener('focusin', ({ target }) => {
  if (
    openingMenu?.contains(target) &&
    target.matches('[data-library-action="delete"], [data-action="remove"]')
  )
    openingMenu.previousElementSibling.focus({ preventScroll: true })
})

// Library: Find jobs sits at the end of the tab row (embedded.css).
document.querySelector('.resume-library-tabs').after(document.getElementById('resume-library-jobs'))

// Edit document: the toolbar keeps one row at every width. Controls that don't fit go into SuperDoc's
// own More menu (its overflow: 'menu', which upstream turns off). SuperDoc fits them by its own width
// estimates (32px a button), which the app's larger controls outgrow, so after each layout the
// width it is given shrinks by whatever still spills over, on its scale (its resize handler re-lays
// it out); a new width starts from its estimate.
// On a phone the page opens in SuperDoc's fit-width mode, not 100% (it follows resizes until a zoom
// is picked). Their Vue apps are the embed's only handle on the editor.
const docsWorkspace = document.getElementById('docs-workspace')
const vueGlobals = (selector) =>
  document.querySelector(selector)?.__vue_app__?.config.globalProperties
let docsToolbar = null,
  toolbarWidth = 0,
  toolbarSpill = 0,
  toolbarCheck = 0
const fitToolbar = () => {
  toolbarCheck = 0
  const bar = docsToolbar.toolbarContainer,
    spill = bar.scrollWidth - bar.clientWidth
  const button =
    bar.querySelector('.sd-toolbar-item-ctn:has([data-item="btn-undo"])')?.offsetWidth || 32
  if (spill <= 0 || toolbarSpill >= toolbarWidth) return
  toolbarSpill += Math.max(32, Math.ceil((spill * 32) / button)) // At least a button, so one goes.
  dispatchEvent(new Event('resize'))
}
new MutationObserver(() => {
  if (docsWorkspace.hasAttribute('aria-busy')) return
  const toolbar = vueGlobals('#docs-toolbar')?.$toolbar
  if (toolbar && toolbar !== docsToolbar) {
    docsToolbar = toolbar
    const available = toolbar.getAvailableWidth.bind(toolbar)
    toolbar.getAvailableWidth = () => {
      const width = available()
      if (width !== toolbarWidth) {
        toolbarWidth = width
        toolbarSpill = 0
      }
      toolbarCheck ||= requestAnimationFrame(fitToolbar) // Once SuperDoc has drawn this layout.
      return width - toolbarSpill
    }
    toolbar.config.hideButtons = true
    dispatchEvent(new Event('resize'))
  }
  if (innerWidth < 768) vueGlobals('#docs-host > div')?.$superdoc?.setZoomMode('fit-width')
}).observe(docsWorkspace, { attributes: true, attributeFilter: ['aria-busy'] })

// Opening Download switches upstream to preview-only, collapsing the editor or Review pane beside
// the paper. Where the paper already shows beside it, the pane comes back in the same task, so the
// collapse is never painted: upstream's resize handler re-applies body[data-workspace-mode].
const download = document.getElementById('toggle-download')
let modeBeforeDownload = null
document.addEventListener(
  'click',
  ({ target }) => {
    const twoPanes = !document
      .querySelector('.preview-pane')
      .classList.contains('is-measurement-only')
    modeBeforeDownload =
      download.contains(target) && twoPanes ? document.body.dataset.workspaceMode : null
  },
  true,
)
document.addEventListener('click', () => {
  const mode = modeBeforeDownload
  modeBeforeDownload = null
  if (!mode || mode === 'preview' || download.getAttribute('aria-expanded') !== 'true') return
  document.body.dataset.workspaceMode = mode
  dispatchEvent(new Event('resize'))
})

// Preserve the original recovery flow, use the shell's wording, and tell the shell at once.
const message = document.getElementById('startup-message')
new MutationObserver(() => {
  if (!message || message.hidden) return
  message.textContent =
    location.protocol === 'https:'
      ? 'The editor did not finish opening. Try again. Your saved work is unchanged.'
      : 'Open the Wall Street Prep workspace launcher in the interview folder, then try again. Your saved resumes remain on this computer.'
  if (parent !== window) parent.postMessage({ type: 'wsp-resume-failed' }, targetOrigin)
}).observe(document.getElementById('startup-recovery'), {
  attributes: true,
  attributeFilter: ['hidden'],
})

// Fetch the document editor's two large modules before "Edit document" is pressed: on pointer or
// keyboard intent, or once the browser is idle after a resume opens (unless the user saves data).
// A resume is open when nothing covers the editor: not the module's start, the library or
// Networking, which closes the library too (it used to start this download).
// modulepreload shares the module map with docs-editor.mjs's import, so nothing downloads twice and
// nothing runs early.
let superdocPrefetched = false
const prefetchSuperdoc = () => {
  if (superdocPrefetched) return
  superdocPrefetched = true
  for (const path of ['superdoc.js', 'engine/docx-engine.es.js']) {
    document.head.append(
      Object.assign(document.createElement('link'), {
        rel: 'modulepreload',
        href: new URL(`assets/superdoc/${path}`, import.meta.url).href,
      }),
    )
  }
}
const editDocument = document.getElementById('preview-edit')
editDocument.addEventListener('pointerenter', prefetchSuperdoc, { once: true })
editDocument.addEventListener('focus', prefetchSuperdoc, { once: true })
const appShell = document.getElementById('app-shell'),
  library = document.getElementById('resume-library-dialog')
const covered = () => appShell.inert || library.open || document.body.dataset.appSection === 'crm'
const uncovering = (act) => {
  const watch = new MutationObserver(act)
  watch.observe(library, { attributes: true, attributeFilter: ['open'] })
  watch.observe(appShell, { attributes: true, attributeFilter: ['inert'] })
  watch.observe(document.body, { attributes: true, attributeFilter: ['data-app-section'] })
  return watch
}
// Until the editor is first uncovered it has no boxes (embedded.css). As it starts, app.js measures
// the editor five times over under the library, each a layout of a page nobody can see: a quarter
// of the Resume Builder's start on a mid-range phone. Set here, so nothing is hidden if this file
// fails. Uncovered, the editor measures again, as it does on the way back from Networking
// (navigation.mjs). The paper's fonts, which laying it out used to ask for, are asked for once the
// app has started (the library's miniatures only ever use Garamond), so the resume last edited
// still opens with its text showing.
document.documentElement.dataset.wspEditorUnseen = ''
const editorSeen = uncovering(() => {
  if (covered()) {
    const paper = getComputedStyle(document.documentElement).getPropertyValue('--document-font')
    if (paper)
      for (const face of ['', 'bold ', 'italic ']) void document.fonts.load(`${face}16px ${paper}`)
    return
  }
  editorSeen.disconnect()
  delete document.documentElement.dataset.wspEditorUnseen
  window.dispatchEvent(new Event('resize'))
})
const prefetchWhenIdle = () => {
  if (superdocPrefetched || navigator.connection?.saveData || covered()) return
  idleWatch.disconnect()
  ;(window.requestIdleCallback || setTimeout)(prefetchSuperdoc)
}
const idleWatch = uncovering(prefetchWhenIdle)
prefetchWhenIdle()

// Networking page chrome (styled in embedded.css). The CRM renders into #crm-workspace after this
// module runs, so wait for its markup, then add the page title once and move the persistent add
// button into it. Generated content is only marked (Today), never moved or rewritten.
const crm = document.getElementById('crm-workspace')
const sizeToWindow = () => {
  let width = innerWidth
  try {
    width = parent.innerWidth
  } catch {} // The outer gutter follows the window, not the iframe.
  document.documentElement.style.setProperty('--wsp-window', `${width}px`) // Library and Networking gutters.
  crm.toggleAttribute('data-phone', width <= 700)
}
addEventListener('resize', sizeToWindow)
sizeToWindow()
function mountNetworking() {
  const topbar = crm.querySelector(':scope > .crm-topbar')
  if (!topbar) return
  const header = document.createElement('header')
  header.className = 'networking-header'
  header.innerHTML =
    '<h1><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M18 21a8 8 0 0 0-16 0"/><circle cx="10" cy="8" r="5"/><path d="M22 20c0-3.37-2-6.5-4-8a5 5 0 0 0-.45-8.3"/></svg>Networking</h1>'
  header.append(crm.querySelector('#crm-add'))
  topbar.before(header)
  // crm.mjs focuses its visually hidden #crm-heading after view changes, clears and the skip link.
  // Mouse users keep that (no ring, the view name is still announced); keyboard users move to
  // something visible: the tab that was pressed, the records, or the page title. When this frame
  // starts, the outer sidebar's focus ring tells how the user arrived; the listeners on both
  // windows keep that current after that, and come off when this document unloads.
  const title = header.querySelector('h1')
  title.tabIndex = -1
  let byPointer = true
  try {
    byPointer = !parent.document.activeElement?.matches(':focus-visible')
  } catch {}
  const listening = new AbortController(),
    { signal } = listening
  const track = (target) => {
    target.addEventListener(
      'pointerdown',
      () => {
        byPointer = true
      },
      { capture: true, signal },
    )
    target.addEventListener(
      'keydown',
      () => {
        byPointer = false
      },
      { capture: true, signal },
    )
  }
  track(window)
  try {
    if (parent !== window) track(parent)
  } catch {}
  addEventListener('pagehide', () => listening.abort())
  crm.addEventListener('focusin', ({ target, relatedTarget: from }) => {
    if (target.id !== 'crm-heading' || byPointer) return
    const next = from?.matches('[data-crm-view]')
      ? from
      : from?.matches('.skip-link')
        ? crm.querySelector('#crm-results')
        : title
    next.focus({ preventScroll: true })
  })
  // One sliding underline for the view tabs (DESIGN.md, The sliding indicator): it slides when the
  // current tab changes and snaps when it first shows or the layout resizes.
  const nav = topbar.querySelector('.crm-nav')
  let placed = false
  const place = (slide) => {
    const tab = nav.querySelector('[aria-current]')
    if (!tab?.offsetWidth) {
      placed = false
      return
    }
    nav.dataset.indicator = slide && placed ? 'slide' : 'snap'
    nav.style.setProperty('--x', `${tab.offsetLeft}px`)
    nav.style.setProperty('--w', `${tab.offsetWidth}px`)
    placed = true
  }
  new MutationObserver(() => place(true)).observe(nav, {
    subtree: true,
    attributeFilter: ['aria-current'],
  })
  new ResizeObserver(() => place(false)).observe(nav)
  return true
}
new MutationObserver((_, observer) => {
  if (!crm.querySelector('.networking-header') && mountNetworking())
    observer.observe(crm, { childList: true, subtree: true })
  for (const node of crm.querySelectorAll('.crm-record-due, .crm-task small, .crm-task-date'))
    node.classList.toggle('is-today', node.textContent.startsWith('Today'))
}).observe(crm, { childList: true })

// Rewrite with AI shows the original bullet as a quote above the suggestion: its fold-out stays open
// (embedded.css styles the summary as a plain label), so it can't read as the suggestion's title.
const copilotSource = document.querySelector('#panel-proposals .copilot-source')
if (copilotSource) {
  copilotSource.open = true
  copilotSource.addEventListener('toggle', () => {
    if (!copilotSource.open) copilotSource.open = true
  })
  copilotSource.querySelector('summary')?.setAttribute('tabindex', '-1')
}

// Rewrite with AI, the quick refinements: chips that send at once (Shorter, More impact, Add a
// number, More formal), a one-line instruction, arrows through the versions, ⌘/Ctrl+Enter to
// replace, and Undo after replacing. Each drives the dialog's own controls (the version's Rewrite
// style and instruction, the version select, Replace bullet, the header's Undo), so the rewrite
// logic stays upstream's. The list re-renders on every change, so the controls are kept as nodes
// and put back after each render.
const copilot = document.getElementById('bullet-copilot')
const proposalList = document.getElementById('proposal-list')
if (copilot && proposalList) {
  const REFINES = [
    ['Shorter', 'shorter', ''],
    [
      'More impact',
      'custom',
      'Lead with a strong action verb and end on the result. Keep every fact as written.',
    ],
    ['Add a number', 'quantitative', ''],
    ['More formal', 'professional', ''],
  ]
  const esc = (value) => CSS.escape(value)
  const activeId = () => proposalList.querySelector('.proposal:not([hidden])')?.dataset.proposalId
  const refineButton = (id) =>
    id && proposalList.querySelector(`[data-refine-proposal="${esc(id)}"]`)
  function refine(style, instruction) {
    const id = activeId()
    const run = refineButton(id)
    const select = id && proposalList.querySelector(`[data-rewrite-style="${esc(id)}"]`)
    const field = id && proposalList.querySelector(`[data-rewrite-instruction="${esc(id)}"]`)
    if (!run || run.disabled || !select || !field) return false
    select.value = style
    field.value = instruction
    run.click()
    return true
  }

  const bar = document.createElement('div')
  bar.className = 'copilot-refine'
  bar.setAttribute('role', 'group')
  bar.setAttribute('aria-label', 'Change the suggestion')
  const chips = document.createElement('div')
  chips.className = 'copilot-chips'
  for (const [label, style, instruction] of REFINES) {
    const chip = document.createElement('button')
    chip.type = 'button'
    chip.textContent = label
    chip.addEventListener('click', () => refine(style, instruction))
    chips.append(chip)
  }
  const ask = document.createElement('form')
  ask.className = 'copilot-ask'
  const askField = document.createElement('input')
  askField.type = 'text'
  askField.maxLength = 300
  askField.enterKeyHint = 'send'
  askField.placeholder = 'Describe a change'
  askField.setAttribute('aria-label', 'Tell Wall Street Prep what to change')
  const askSend = document.createElement('button')
  askSend.type = 'submit'
  askSend.setAttribute('aria-label', 'Rewrite with this change')
  askSend.innerHTML =
    '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12h14M13 6l6 6-6 6"/></svg>'
  ask.append(askField, askSend)
  ask.addEventListener('submit', (event) => {
    event.preventDefault()
    const instruction = askField.value.trim()
    if (instruction && refine('custom', instruction)) askField.value = ''
  })
  bar.append(chips, ask)

  // ‹ 1 of 3 ›: steps the dialog's version select, which re-renders the suggestion
  const stepper = document.createElement('div')
  stepper.className = 'copilot-versions'
  stepper.setAttribute('role', 'group')
  stepper.setAttribute('aria-label', 'Versions')
  const stepButton = (step, label, path) => {
    const button = document.createElement('button')
    button.type = 'button'
    button.dataset.step = String(step)
    button.setAttribute('aria-label', label)
    button.innerHTML = `<svg viewBox="0 0 24 24" aria-hidden="true"><path d="${path}"/></svg>`
    return button
  }
  const previous = stepButton(-1, 'Previous version', 'm15 18-6-6 6-6')
  const next = stepButton(1, 'Next version', 'm9 18 6-6-6-6')
  const count = document.createElement('span')
  count.setAttribute('aria-live', 'polite')
  stepper.append(previous, count, next)
  let refocus = null
  stepper.addEventListener('click', (event) => {
    const button = event.target.closest('[data-step]')
    const select = proposalList.querySelector('#proposal-version')
    if (!button || button.disabled || !select) return
    select.selectedIndex += Number(button.dataset.step)
    refocus = button.dataset.step
    select.dispatchEvent(new Event('change', { bubbles: true }))
  })

  // After replacing (or adding): close, then a toast with Undo (the header's, so ⌘/Ctrl+Z agrees)
  const seen = new Set()
  const undoToast = document.createElement('div')
  undoToast.className = 'toast copilot-toast'
  undoToast.setAttribute('role', 'status')
  undoToast.hidden = true
  const undoText = document.createElement('span')
  const undoButton = document.createElement('button')
  undoButton.type = 'button'
  undoButton.textContent = 'Undo'
  undoToast.append(undoText, undoButton)
  document.body.append(undoToast)
  let undoTimer = 0
  undoButton.addEventListener('click', () => {
    undoToast.hidden = true
    document.getElementById('undo')?.click()
  })
  function applied(message) {
    clearTimeout(undoTimer)
    undoText.textContent = /added/i.test(message) ? 'Bullet added' : 'Bullet replaced'
    undoToast.hidden = false
    undoTimer = setTimeout(() => {
      undoToast.hidden = true
    }, 8000)
    requestAnimationFrame(() => document.getElementById('close-proposals')?.click())
  }

  const place = () => {
    const option = activeId()
    if (!option) return
    const run = refineButton(option)
    const busy = !run || run.disabled
    for (const control of [...chips.children, askField, askSend]) control.disabled = busy
    if (!bar.isConnected) proposalList.append(bar)
    const select = proposalList.querySelector('#proposal-version')
    if (select) {
      const index = select.selectedIndex
      const total = select.options.length
      count.textContent = `${index + 1} of ${total}`
      previous.disabled = select.disabled || index <= 0
      next.disabled = select.disabled || index >= total - 1
      if (!stepper.isConnected) proposalList.append(stepper)
      if (refocus) {
        const target =
          refocus === '1' && !next.disabled ? next : previous.disabled ? next : previous
        target.focus({ preventScroll: true })
        refocus = null
      }
    } else stepper.remove()
    const replace = proposalList.querySelector(
      `[data-accept-proposal="${esc(option)}"][data-apply-mode="replace"]`,
    )
    replace?.setAttribute('aria-keyshortcuts', 'Meta+Enter Control+Enter')
    const done = proposalList.querySelector(`[data-proposal-id="${esc(option)}"] .proposal-applied`)
    if (done && !seen.has(`${option}:${done.textContent}`)) {
      seen.add(`${option}:${done.textContent}`)
      applied(done.textContent)
    }
  }
  new MutationObserver(place).observe(proposalList, { childList: true })

  copilot.addEventListener('keydown', (event) => {
    if (event.key !== 'Enter' || !(event.metaKey || event.ctrlKey)) return
    const option = activeId()
    const replace =
      option &&
      proposalList.querySelector(
        `[data-accept-proposal="${esc(option)}"][data-apply-mode="replace"]`,
      )
    if (!replace || replace.disabled) return
    event.preventDefault()
    replace.click()
  })
}

// The rail's section icon (embedded.css) reads its kind from the entries' markup; leadership is an
// experience section by type, told apart only by its title, as the Resume score's own check does.
const editorSections = document.getElementById('editor-sections')
if (editorSections) {
  const tagLeadership = () => {
    for (const row of editorSections.querySelectorAll(':scope > .section-editor-row')) {
      const title =
        row.querySelector(':scope > details > summary > strong')?.firstChild?.textContent ?? ''
      row.toggleAttribute(
        'data-wsp-leadership',
        /leadership|activit|extracurricular|volunteer|involvement/i.test(title),
      )
    }
  }
  // A paired field whose value would be cut in a half-row input takes the whole row (.field-wide in
  // embedded.css). Measured against the narrower half-row column, never its current width, so a
  // field can't flip back and forth; DOM and tab order stay as they are.
  const measure = document.createElement('canvas').getContext('2d')
  // Every field is measured before any is changed: a class set between two measurements makes the
  // page lay itself out again for each field (0.15 s on a mid-range phone).
  let measuredAt = 0 // the rail's width then; 0 when they changed while the rail was not shown
  const widenFields = () => {
    measuredAt = editorSections.clientWidth
    const wide = new Map()
    for (const grid of editorSections.querySelectorAll('.field-grid.two')) {
      if (grid.closest('.personal-editor') || !grid.clientWidth) continue
      const gap = parseFloat(getComputedStyle(grid).columnGap) || 0
      const half = (grid.clientWidth - gap) / 2.2
      for (const input of grid.querySelectorAll(':scope > .field > input')) {
        const style = getComputedStyle(input)
        measure.font = style.font
        const room =
          half -
          parseFloat(style.paddingLeft) -
          parseFloat(style.paddingRight) -
          parseFloat(style.borderLeftWidth) -
          parseFloat(style.borderRightWidth)
        wide.set(input.parentElement, measure.measureText(input.value).width > room)
      }
    }
    for (const [field, cut] of wide) field.classList.toggle('field-wide', cut)
  }
  // Not while the editor is covered: measuring then was a tenth of a second on a mid-range phone,
  // twice as the module started, for fields nobody could see. Fields that changed under cover are
  // measured as the editor is uncovered, before it is painted.
  let widenFrame = 0
  let unmeasured = false
  const widenSoon = () => {
    cancelAnimationFrame(widenFrame)
    unmeasured = covered()
    if (!unmeasured) widenFrame = requestAnimationFrame(widenFields)
  }
  uncovering(() => unmeasured && widenSoon())
  new MutationObserver(() => {
    tagLeadership()
    widenSoon()
  }).observe(editorSections, { childList: true, subtree: true, characterData: true })
  // Shown again at the width its fields were measured at (back from Networking), nothing has changed.
  new ResizeObserver(() => {
    const width = editorSections.clientWidth
    if (width && width !== measuredAt) widenSoon()
  }).observe(editorSections)
  editorSections.addEventListener('input', widenSoon)
  editorSections.addEventListener('toggle', widenSoon, true)
  tagLeadership()
  widenSoon()
}
