(() => {
  const views = new Set(['coach', 'practice', 'library', 'progress', 'settings']);
  let desiredView = new URL(location.href).searchParams.get('view') || 'coach';
  if (!views.has(desiredView)) desiredView = 'coach';
  let hostView = desiredView;
  let desiredTheme = null;
  let interviewRole = 'Investment Banking';
  let ready = false;
  let checkedInitialHistory = false;
  let historyPreference = null;
  let restoreHostFocus = null;
  let responseMenu = null;
  document.documentElement.dataset.embeddedHost = hostView;
  let revealPending = false;
  let hostActive = true;
  function stopActivity() {
    document.querySelector('.speech-dictation-stop')?.click();
    document.querySelector('.coach-stop:not(:disabled)')?.click();
  }
  const originalFetch = window.fetch.bind(window);
  window.fetch = async (input, options) => {
    const url = new URL(input instanceof Request ? input.url : input, location.href);
    if (url.origin === location.origin && /^\/api\/(?:coach(?:\/|$)|books(?:\/|$)|study-playlists(?:\/|$)|question-reports$)/.test(url.pathname)) {
      // A chat turn carries the student's progress summary from the host app (src/lib/coachContext.ts),
      // read through the same-origin parent; standalone, or if it fails, the turn goes without it.
      if (url.pathname === '/api/coach' && typeof options?.body === 'string') {
        try {
          const body = JSON.parse(options.body);
          const context = body?.protocolVersion === 2 && parent !== window ? await parent.wspCoachContext?.() : null;
          if (typeof context === 'string' && context.length <= 3000) options = { ...options, body: JSON.stringify({ ...body, studentContext: context }) };
        } catch { /* Send the Coach's own request unchanged. */ }
      }
      url.pathname = url.pathname.replace('/api/', '/coach-api/');
      input = input instanceof Request ? new Request(url, input) : url;
    }
    const method = options?.method ?? (input instanceof Request ? input.method : 'GET');
    if (url.origin === location.origin && method.toUpperCase() === 'POST' && /^\/coach-api\/(?:coach(?:\/(?:title|note-cleanup|passage-summary))?|study-playlists\/generate|live\/(?:session|delegate))$/.test(url.pathname)) {
      try {
        const key = localStorage.getItem('wsp-owner-key');
        if (key) {
          const headers = new Headers(options?.headers ?? (input instanceof Request ? input.headers : undefined));
          headers.set('X-WSP-Owner', key);
          options = { ...options, headers, redirect: 'error' };
        }
      } catch { /* Ordinary access still works when local storage is blocked. */ }
    }
    return originalFetch(input, options);
  };
  function closeHistory() {
    // A responsive reset belongs to the host's sidebar action, not the chat rail.
    // Preserve that host focus when the supplied close animation focuses its toggle.
    try {
      const active = parent.document.activeElement;
      if (parent !== window && active !== window.frameElement && active?.focus) restoreHostFocus = active;
    } catch { /* Standalone or cross-origin embeds keep their own focus. */ }
    document.querySelector('.coach-history-close')?.click();
  }
  document.addEventListener('focusin', event => {
    if (!restoreHostFocus || !event.target.matches('.coach-control-rail > button[aria-controls="coach-chat-list"]')) return;
    const target = restoreHostFocus;
    restoreHostFocus = null;
    if (target.isConnected && parent.document.activeElement === window.frameElement) target.focus({ preventScroll: true });
  });
  document.addEventListener('pointerdown', () => { restoreHostFocus = null; }, true);
  document.addEventListener('keydown', () => { restoreHostFocus = null; }, true);
  // On a phone the composer stays one row until its words wrap; then the field takes the whole width
  // (data-wsp-tall, coach/embedded.css) until it's emptied, so it never flips back while typing.
  // It measures only while one row holds words, not on every streamed mutation.
  function fitComposer() {
    const composer = document.querySelector('.coach-session .coach-composer[data-compact="true"]');
    const field = composer?.querySelector('.coach-composer-input');
    if (!field) return;
    if (field.value === '') return composer.removeAttribute('data-wsp-tall');
    if (composer.hasAttribute('data-wsp-tall')) return;
    const style = getComputedStyle(field);
    const lines = (field.scrollHeight - parseFloat(style.paddingTop) - parseFloat(style.paddingBottom)) / parseFloat(style.lineHeight);
    if (lines > 1.5) composer.setAttribute('data-wsp-tall', '');
  }
  document.addEventListener('input', event => { if (event.target.matches?.('.coach-composer-input')) fitComposer(); }, true);
  function tailorCoach() {
    if (hostView !== 'coach') return;
    fitComposer();
    if (!hostActive) stopActivity();
    const menu = document.querySelector('.coach-view .coach-response-menu');
    if (menu !== responseMenu) {
      responseMenu = menu;
      // Below the answer, unless that would cover the composer: then above it. Measured before
      // the first paint, so it never flashes in the wrong place.
      const composer = document.querySelector('.coach-view .coach-composer');
      if (menu && composer && menu.getBoundingClientRect().bottom > composer.getBoundingClientRect().top) menu.setAttribute('data-wsp-above', '');
      // Below-answer menus may extend past the transcript edge; reveal them once.
      if (menu && hostActive) requestAnimationFrame(() => {
        if (menu.isConnected) menu.scrollIntoView({ block: 'nearest', inline: 'nearest', behavior: 'instant' });
      });
    }
    // Empty chat history should not take a third of the workspace on first entry.
    // Invoke the original close action once; later user choices remain in charge.
    if (hostView === 'coach' && !checkedInitialHistory) {
      const drawer = document.querySelector('.coach-history-drawer');
      if (drawer) {
        checkedInitialHistory = true;
        if (drawer.querySelector('.coach-chat-list-empty') && !drawer.querySelector('.coach-history-row')) {
          historyPreference = false;
          closeHistory();
        }
      } else if (document.querySelector('.coach-control-rail')) {
        checkedInitialHistory = true;
        historyPreference = false;
      }
    }
    // The supplied Coach resets history at its responsive breakpoint. A collapsed
    // outer navigation must not undo the student's explicit closed history choice.
    if (historyPreference === false && document.querySelector('.coach-view')?.dataset.chatsOpen === 'true') {
      closeHistory();
    }
    const plan = document.querySelector('.coach-starters > button:first-child');
    if (plan) {
      if (plan.textContent !== 'Build a prep plan') plan.textContent = 'Build a prep plan';
      plan.value = `Build a ${interviewRole} interview preparation plan.`;
    }
    const intro = document.querySelector('.coach-general-intro-full');
    const copy = `Work through ${interviewRole} questions, strengthen an answer, or plan your prep.`;
    if (intro && intro.textContent !== copy) intro.textContent = copy;
  }
  function synchronize() {
    const shell = document.querySelector('.app-shell[data-app-ready="true"]');
    if (!shell) return;
    document.documentElement.dataset.embeddedView = desiredView;
    document.documentElement.dataset.embeddedHost = hostView;
    const button = document.querySelector(`.workspace-tab[data-view="${desiredView}"]`);
    if (button && !button.disabled && button.getAttribute('aria-current') !== 'page') button.click();
    if (desiredTheme && shell.dataset.theme !== desiredTheme) document.querySelector('.brand-row .theme-switch')?.click();
    tailorCoach();
    if (!ready && !revealPending) {
      // The generic shell can finish before Coach exists. Reveal only the usable
      // requested surface, after its initial history layout has been applied.
      const surfaceReady = hostView !== 'coach' || document.querySelector('.coach-view .coach-composer, .coach-view [role="alert"]');
      if (!surfaceReady) return;
      revealPending = true;
      requestAnimationFrame(() => requestAnimationFrame(() => {
        ready = true;
        document.documentElement.dataset.embeddedReady = 'true';
        parent.postMessage({ type: 'wsp-coach-ready' }, location.origin);
      }));
    }
  }
  window.addEventListener('message', event => {
    if (event.source !== parent || event.origin !== location.origin) return;
    if (event.data?.type === 'wsp-coach-visibility' && typeof event.data.active === 'boolean') {
      hostActive = event.data.active;
      if (!hostActive) stopActivity();
      return;
    }
    if (event.data?.type === 'wsp-coach-navigate' && views.has(event.data.view)) {
      desiredView = hostView = event.data.view;
      if (typeof event.data.role === 'string' && event.data.role.length <= 100) interviewRole = event.data.role;
    }
    else if (event.data?.type === 'wsp-theme' && ['dark', 'light'].includes(event.data.theme)) desiredTheme = event.data.theme;
    else if (event.data?.type === 'wsp-coach-request') {
      // Ask, attach, a bank question, a saved chat (thread) or a chat's pin from the host app. The Coach (build-coach.mjs host
      // transform) takes it from here, or on mount if it isn't listening yet.
      const { kind, text, id, answerShown, pinned, files } = event.data.request ?? {};
      // Ask's files: what the Coach composer would stage (CoachLocalFileAttachment), at most three.
      const file = f => typeof f?.name === 'string' && f.name.length <= 120 && typeof f.type === 'string' && f.type.length <= 100
        && Number.isFinite(f.size) && f.size >= 0 && f.size <= 12288 && typeof f.content === 'string' && f.content.length <= 12288;
      const request = kind === 'ask' && typeof text === 'string' && text.trim() && text.length <= 8000
          ? (files === undefined ? { kind, text } : Array.isArray(files) && files.length <= 3 && files.every(file)
            ? { kind, text, files: files.map(({ name, type, size, content }) => ({ name, type, size, content })) } : null)
        : kind === 'attach' ? { kind }
        : kind === 'question' && typeof id === 'string' && id.length <= 100 && typeof answerShown === 'boolean' ? { kind, id, answerShown }
        : kind === 'thread' && typeof id === 'string' && id.length <= 100 ? { kind, id }
        : kind === 'pin' && typeof id === 'string' && id.length <= 100 && typeof pinned === 'boolean' ? { kind, id, pinned }
        : null;
      if (!request) return;
      window.__wspCoachRequest = request;
      document.dispatchEvent(new Event('wsp-coach-request'));
      return;
    }
    else return;
    synchronize();
  });
  window.addEventListener('pagehide', () => {
    // A destroyed iframe does not run React unmount effects. Reuse its explicit
    // stop controls while the document still owns the microphone and transport.
    stopActivity();
  });
  // The verified source renders plan, quiz, then mock in this fixed starter group.
  // Capture before React handles it so both entry points share the primary Mock flow.
  document.addEventListener('click', event => {
    if (parent === window || hostView !== 'coach') return;
    if (event.target.closest('.coach-control-rail > button[aria-controls="coach-chat-list"]')) historyPreference = true;
    if (event.target.closest('.coach-history-close')) historyPreference = false;
    if (!event.target.closest('.coach-view .coach-starters > button:nth-of-type(3)')) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    parent.postMessage({ type: 'wsp-coach-start-mock' }, location.origin);
  }, true);
  // History is revealed by an explicit click, avoiding accidental hover previews.
  document.addEventListener('pointermove', event => {
    if (hostView === 'coach' && historyPreference === false && event.target.closest('.coach-control-rail > button[aria-controls="coach-chat-list"]')) event.stopImmediatePropagation();
  }, true);
  document.addEventListener('DOMContentLoaded', () => {
    const observer = new MutationObserver(() => {
      if (!ready) synchronize();
      tailorCoach();
    });
    observer.observe(document.body, { childList: true, subtree: true, attributes: true, attributeFilter: ['data-app-ready', 'data-chats-open'] });
    document.addEventListener('click', event => {
      // A clicked Jump to latest keeps focus, and the Coach keeps a focused one showing even once
      // it's at the bottom; let it go, as in ChatGPT. Pressed from the keyboard it keeps focus.
      if (event.detail) event.target.closest('.coach-jump-latest')?.blur();
      const tab = event.target.closest('.workspace-tab[data-view]');
      if (tab && views.has(tab.dataset.view)) {
        desiredView = tab.dataset.view;
        document.documentElement.dataset.embeddedView = desiredView;
      }
    });
    synchronize();
  });
})();
