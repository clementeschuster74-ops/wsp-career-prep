(() => {
  const views = new Set(['coach', 'practice', 'paper-lbo', 'library', 'progress', 'settings']);
  let desiredView = new URL(location.href).searchParams.get('view') || 'coach';
  if (!views.has(desiredView)) desiredView = 'coach';
  let hostView = desiredView;
  let desiredTheme = null;
  let interviewRole = 'Investment Banking';
  let ready = false;
  let checkedInitialHistory = false;
  let historyPreference = null;
  let restoreHostFocus = null;
  let paperLaunchRequested = false;
  let voiceFailure = null;
  let responseMenu = null;
  document.documentElement.dataset.embeddedHost = hostView;
  let revealPending = false;
  let hostActive = true;
  function stopActivity() {
    document.querySelector('.coach-voice-exit:not(:disabled)')?.click();
    document.querySelector('.speech-dictation-stop')?.click();
    document.querySelector('.coach-stop:not(:disabled)')?.click();
  }
  function showVoiceFailure() {
    const notices = document.querySelector('.coach-voice-panel[data-lifecycle="error"] .coach-voice-notices');
    const existing = document.getElementById('wsp-coach-voice-recovery');
    if (!voiceFailure) { existing?.remove(); return; }
    if (!notices || existing) return;
    const recovery = document.createElement('div');
    recovery.id = 'wsp-coach-voice-recovery';
    recovery.setAttribute('role', 'alert');
    const message = document.createElement('p');
    message.textContent = voiceFailure === 'billing'
      ? 'Voice is unavailable because the connected Gemini account has a billing or quota limit. You can keep typing.'
      : 'Voice could not connect. Try again or keep typing.';
    const button = document.createElement('button');
    button.type = 'button'; button.textContent = 'Keep typing';
    button.onclick = () => document.querySelector('.coach-voice-exit')?.click();
    recovery.append(message, button); notices.append(recovery);
  }
  document.addEventListener('wsp-coach-voice-error', event => {
    voiceFailure = event.detail;
    showVoiceFailure();
  });
  const originalFetch = window.fetch.bind(window);
  window.fetch = (input, options) => {
    const url = new URL(input instanceof Request ? input.url : input, location.href);
    if (url.origin === location.origin && /^\/api\/(?:coach(?:\/|$)|books(?:\/|$)|study-playlists(?:\/|$)|question-reports$)/.test(url.pathname)) {
      url.pathname = url.pathname.replace('/api/', '/coach-api/');
      input = input instanceof Request ? new Request(url, input) : url;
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
  function tailorCoach() {
    if (hostView !== 'coach') return;
    if (!hostActive) stopActivity();
    const menu = document.querySelector('.coach-view .coach-response-menu');
    if (menu !== responseMenu) {
      responseMenu = menu;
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
    const button = document.querySelector(`.workspace-tab[data-view="${desiredView === 'paper-lbo' ? 'practice' : desiredView}"]`);
    if (button && !button.disabled && button.getAttribute('aria-current') !== 'page') button.click();
    if (desiredTheme && shell.dataset.theme !== desiredTheme) document.querySelector('.brand-row .theme-switch')?.click();
    if (desiredView === 'paper-lbo') {
      const paper = document.querySelector('.paper-lbo-practice');
      if (!paper) {
        const launcher = document.querySelector('.paper-lbo-launcher');
        if (launcher && !paperLaunchRequested) { paperLaunchRequested = true; launcher.click(); }
        return;
      }
      const back = paper.querySelector('.paper-lbo-return button');
      if (back) {
        back.setAttribute('aria-label', 'Back to questions');
        const label = [...back.childNodes].find(node => node.nodeType === Node.TEXT_NODE && node.textContent.trim());
        if (label && label.textContent !== 'Back to questions') label.textContent = 'Back to questions';
      }
    }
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
      if (event.data.view !== desiredView) paperLaunchRequested = false;
      desiredView = hostView = event.data.view;
      if (typeof event.data.role === 'string' && event.data.role.length <= 100) interviewRole = event.data.role;
    }
    else if (event.data?.type === 'wsp-theme' && ['dark', 'light'].includes(event.data.theme)) desiredTheme = event.data.theme;
    else if (event.data?.type === 'wsp-coach-request') {
      // Ask, attach or a bank question from the host app. The Coach (build-coach.mjs host
      // transform) takes it from here, or on mount if it isn't listening yet.
      const { kind, text, id, answerShown } = event.data.request ?? {};
      const request = kind === 'ask' && typeof text === 'string' && text.trim() && text.length <= 8000 ? { kind, text }
        : kind === 'attach' ? { kind }
        : kind === 'question' && typeof id === 'string' && id.length <= 100 && typeof answerShown === 'boolean' ? { kind, id, answerShown }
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
      if (!ready || desiredView === 'paper-lbo') synchronize();
      showVoiceFailure();
      tailorCoach();
    });
    observer.observe(document.body, { childList: true, subtree: true, attributes: true, attributeFilter: ['data-app-ready', 'data-chats-open'] });
    document.addEventListener('click', event => {
      if (hostView === 'paper-lbo' && event.target.closest('.paper-lbo-return button')) {
        desiredView = 'practice';
        parent.postMessage({ type: 'wsp-paper-lbo-back' }, location.origin);
        return;
      }
      const tab = event.target.closest('.workspace-tab[data-view]');
      if (tab && views.has(tab.dataset.view)) {
        desiredView = tab.dataset.view;
        document.documentElement.dataset.embeddedView = desiredView;
      }
    });
    synchronize();
  });
})();
