;(() => {
  const views = new Set(['coach', 'practice', 'library', 'progress', 'settings'])
  let desiredView = new URL(location.href).searchParams.get('view') || 'coach'
  if (!views.has(desiredView)) desiredView = 'coach'
  let hostView = desiredView
  let desiredTheme = null
  let interviewRole = 'Investment Banking'
  let ready = false
  let checkedInitialHistory = false
  let historyPreference = null
  let restoreHostFocus = null
  let responseMenu = null
  document.documentElement.dataset.embeddedHost = hostView
  // Where the build made the Coach's script a file, it also holds the page's fonts in a stylesheet
  // that applies to nothing (scripts/split-coach.mjs): the page is read long before the script is
  // here, and the text font would download beside the script and slow it. The fonts apply once
  // the script has arrived and the page is read, so the font downloads while the Coach starts.
  let scriptHere = false
  const fonts = () =>
    scriptHere && document.querySelector('style[data-wsp-fonts]')?.removeAttribute('media')
  const arrivals = new PerformanceObserver((list) => {
    if (list.getEntries().some((entry) => /\/coach\/files\/[0-9a-f]{16}\.js$/.test(entry.name)))
      arrived()
  })
  const arrived = () => {
    arrivals.disconnect()
    scriptHere = true
    fonts()
  }
  arrivals.observe({ type: 'resource', buffered: true })
  document.addEventListener('readystatechange', fonts) // read: the stylesheet is in the page
  document.addEventListener('DOMContentLoaded', arrived) // the script has run, wherever it was
  let revealPending = false
  let hostActive = true
  // `now`: the page is going away, so voice releases at once instead of closing gracefully.
  function stopActivity(now = false) {
    document.querySelector('.speech-dictation-stop')?.click()
    document.querySelector('.coach-stop:not(:disabled)')?.click()
    if (now) voiceUnsubscribe?.()
    if (voice && voice.getSnapshot().status !== 'closing') voice.end('hidden', now)
    // A reply being read aloud stops too: it mustn't play on after leaving the Coach.
    window.speechSynthesis?.cancel()
  }
  // The recorder (dictation) as in the app's own composer (src/components/shared/AIComposer.tsx): it
  // takes the whole bar (coach/embedded.css) with Cancel at its left and the app's waveform, Stop
  // gets focus, and Send is ready the moment the mic opens: one press stops, waits for the last
  // words, then sends them. Cancel stops the same way, then drops the words and puts back the draft
  // from before dictation, exactly (empty stays empty), with the caret after it. The
  // Coach keeps Send disabled while recording, so it's enabled here; React leaves it be, since its
  // own prop doesn't change until recording ends. This script runs before the Coach, so it can keep
  // the recognizer, whose late `end` brings the last phrase.
  let recognizer = null
  let heardAt = 0
  // The app's dictation and voice, as on every other screen: OpenAI transcription in the browser
  // recognizer's shape (src/lib/dictation.ts, which falls back to the browser's own), and OpenAI's
  // voice for the Coach's read-aloud (src/lib/speech.ts playLine), the browser's voice if it fails.
  if (parent !== window && parent.wspRecognition) {
    window.SpeechRecognition = window.webkitSpeechRecognition = parent.wspRecognition
  }
  const synth = window.speechSynthesis
  if (synth && parent !== window && parent.wspSpeak) {
    const speakNative = synth.speak.bind(synth)
    const cancelNative = synth.cancel.bind(synth)
    let line = null
    synth.speak = (utterance) => {
      line?.stop()
      const job = (line = parent.wspSpeak(utterance.text))
      job.done.then((how) => {
        if (line !== job) return
        line = null
        if (how === 'failed') speakNative(utterance)
        else if (how !== 'stopped') utterance.onend?.(new Event('end'))
      })
    }
    synth.cancel = () => {
      line?.stop()
      line = null
      cancelNative()
    }
  }
  for (const name of ['SpeechRecognition', 'webkitSpeechRecognition']) {
    const Native = window[name]
    if (typeof Native === 'function')
      window[name] = class extends Native {
        constructor() {
          super()
          recognizer = this
          this.addEventListener('result', () => {
            heardAt = performance.now()
          })
        }
      }
  }
  let recorder = null
  let stopWave = null
  let sendBefore = null
  let draftBefore = ''
  let flushing = false
  // Lucide's X, as the app composer's Cancel.
  const cancelButton = document.createElement('button')
  cancelButton.type = 'button'
  cancelButton.className = 'wsp-dictation-cancel'
  cancelButton.setAttribute('aria-label', 'Cancel dictation')
  cancelButton.title = 'Cancel dictation'
  cancelButton.innerHTML =
    '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M18 6 6 18"/><path d="m6 6 12 12"/></svg>'
  const composerSend = () => document.querySelector('.coach-session .coach-send')
  const composerField = () => document.querySelector('.coach-session .coach-composer-input')
  const setAttribute = (element, name, value) =>
    value === null ? element.removeAttribute(name) : element.setAttribute(name, value)
  function tailorRecorder() {
    const next = document.querySelector(
      '.coach-session .speech-dictation-listening[data-state="recording"]',
    )
    const send = composerSend()
    if (next !== recorder) {
      stopWave?.()
      stopWave = null
      // Stopped with nothing heard: Send goes back to how the Coach left it. With words, React has set it.
      if (sendBefore && send && !composerField()?.value.trim()) {
        send.disabled = true
        setAttribute(send, 'title', sendBefore.title)
        setAttribute(send, 'aria-describedby', sendBefore.describedBy)
      }
      sendBefore = null
      recorder = next
      cancelButton.remove()
      if (next) {
        draftBefore = composerField()?.value ?? ''
        next.before(cancelButton)
        next.querySelector('.speech-dictation-stop')?.focus()
        drawWave(next)
      }
    }
    if (recorder && send?.disabled) {
      sendBefore ??= {
        title: send.getAttribute('title'),
        describedBy: send.getAttribute('aria-describedby'),
      }
      send.disabled = false
      send.title = 'Send'
      send.removeAttribute('aria-describedby')
    }
  }
  // Standalone, or if the app's waveform fails, the Coach's own level bars stay.
  function drawWave(listening) {
    const bars = listening.querySelector('.speech-dictation-bars')
    if (!bars || parent === window) return
    const canvas = document.createElement('canvas')
    canvas.className = 'wsp-composer-wave'
    canvas.setAttribute('aria-hidden', 'true')
    try {
      const stop = parent.wspWaveform?.(canvas, () => heardAt)
      if (!stop) return
      bars.append(canvas)
      stopWave = () => {
        stop()
        canvas.remove()
      }
    } catch {
      /* The Coach's own bars stay. */
    }
  }
  const frames = () =>
    new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve)))
  // Stops the recorder through the Coach's own Stop, resolving once the recognizer's last phrase
  // has landed in the field. The last phrase comes with `end`, once it's transcribed (a second or
  // two); the cap only guards a recognizer that never ends. (Words arriving after it would stay in
  // the field.)
  function stopRecorder() {
    flushing = true
    const said = recognizer
      ? new Promise((resolve) => {
          recognizer.addEventListener('end', resolve, { once: true })
          setTimeout(resolve, 30000)
        })
      : Promise.resolve()
    recorder.querySelector('.speech-dictation-stop')?.click()
    return said.then(frames).then(() => {
      flushing = false
    })
  }
  const toField = () => {
    const field = composerField()
    field?.focus()
    field?.setSelectionRange(field.value.length, field.value.length)
  }
  cancelButton.addEventListener('click', () => {
    if (!recorder || flushing) return
    const draft = draftBefore
    stopRecorder().then(() => {
      const field = composerField()
      if (field && field.value !== draft) fill(field, draft)
      if (hostActive) requestAnimationFrame(toField)
    })
  })
  document.addEventListener(
    'click',
    (event) => {
      if (!event.target.closest?.('.coach-session .coach-send') || (!recorder && !flushing)) return
      event.preventDefault()
      event.stopImmediatePropagation()
      if (flushing) return
      stopRecorder().then(() => {
        // Left the Coach meanwhile: the words stay in the field for when the student returns.
        if (!hostActive) return
        const send = composerSend()
        if (send && !send.disabled) return send.click()
        // Nothing heard: back to the field, as in the app's composer.
        toField()
      })
    },
    true,
  )
  // GPT-Live voice, as on the AI Coach start screen, runs in the app (src/lib/coachBridge.ts), so the
  // tab keeps one voice session and its audio plays there. Each turn GPT-Live hands to the Coach goes
  // through this composer as a typed message, so it's saved in the open chat and the written answer
  // stays in the chat; voice says it briefly. Greetings and small talk GPT-Live answers itself.
  // Voice state (DESIGN.md "Voice state"): "+" and the field stay (Enter speaks what's typed through
  // the same path), the app's orb, Mute and End replace dictation, voice and Send, and one status
  // line says what the voice can't: connecting, ending, the time notice or an error.
  const VOICE_UNAVAILABLE = "Voice isn't available right now. You can keep typing." // src/lib/liveVoice.ts
  const VOICE_ON = ['connecting', 'listening', 'speaking', 'thinking', 'closing']
  let voice = null
  let voiceUnsubscribe = null
  const voiceButton = (className, label, paths) => {
    const button = document.createElement('button')
    button.type = 'button'
    button.className = className
    button.setAttribute('aria-label', label)
    button.title = label
    button.innerHTML = `<svg viewBox="0 0 24 24" aria-hidden="true">${paths}</svg>`
    return button
  }
  // Lucide's MicOff and X, as in the app's composer.
  const muteButton = voiceButton(
    'wsp-voice-mute',
    'Mute microphone',
    '<path d="M12 19v3"/><path d="M15 9.34V5a3 3 0 0 0-5.68-1.33"/><path d="M16.95 16.95A7 7 0 0 1 5 12v-2"/><path d="M18.89 13.23A7 7 0 0 0 19 12v-2"/><path d="m2 2 20 20"/><path d="M9 9v3a3 3 0 0 0 5.12 2.12"/>',
  )
  const endButton = voiceButton(
    'wsp-voice-end',
    'End voice',
    '<path d="M18 6 6 18"/><path d="m6 6 12 12"/>',
  )
  muteButton.addEventListener('click', () => voice?.setMuted(!voice.getSnapshot().muted))
  // The app's voice orb, small in the pill (parent.wspOrb: Orb.css and src/lib/orb.ts's pace): it
  // breathes slowly while listening (muted too, as in the AI Coach), shimmers while the voice
  // speaks, and thinks between turns and while connecting. aria-hidden: the status line speaks.
  // Standalone it isn't there; under reduced motion it stands still (Orb.css).
  const voiceOrb = document.createElement('div')
  voiceOrb.className = 'wsp-voice-orb'
  voiceOrb.setAttribute('aria-hidden', 'true')
  let orbShown = ''
  function paceVoiceOrb() {
    const kit = parent !== window ? parent.wspOrb : null
    if (!kit || !voiceOrb.isConnected) return
    if (!voiceOrb.firstChild) {
      document.head.append(Object.assign(document.createElement('style'), { textContent: kit.css }))
      voiceOrb.innerHTML =
        '<div class="orb"><span class="orb-cloud orb-cloud-a"></span><span class="orb-cloud orb-cloud-b"></span><span class="orb-cloud orb-cloud-c"></span></div>'
    }
    const status = voice?.getSnapshot().status
    const next =
      status === 'speaking' ? 'speaking' : status === 'listening' ? 'listening' : 'thinking'
    if (next === orbShown) return
    voiceOrb.firstChild.className = `orb orb-${(orbShown = next)}`
    kit.pace(voiceOrb.firstChild, next)
  }
  endButton.addEventListener('click', () => voice?.end())
  const voiceStatus = document.createElement('p')
  voiceStatus.className = 'wsp-voice-status'
  voiceStatus.setAttribute('role', 'status')
  // The line takes room above the bar, so a transcript read to its end stays at its end. In a new
  // chat it sits under the bar and the starters move down by its height (--wsp-voice-room), so the
  // heading and the bar never move.
  const say = (text) => {
    if (voiceStatus.textContent === text) return
    const session = voiceStatus.closest('.coach-session')
    const atEnd = session && session.scrollHeight - session.scrollTop - session.clientHeight < 2
    voiceStatus.textContent = text
    if (atEnd) session.scrollTop = session.scrollHeight
    session?.style.setProperty('--wsp-voice-room', `${voiceStatus.offsetHeight}px`)
  }
  const voiceTrigger = () => document.querySelector('.coach-session [data-coach-voice-trigger]')
  const markVoice = (trigger, ready) => {
    if (!trigger) return
    setAttribute(trigger, 'aria-disabled', ready ? null : 'true')
    trigger.title = ready ? 'Start voice conversation' : VOICE_UNAVAILABLE
  }
  let wasStreaming = false
  function tailorVoice() {
    const dock = document.querySelector('.coach-session > .coach-composer-dock')
    if (dock && voiceStatus.parentNode !== dock) dock.prepend(voiceStatus)
    // A line left from voice that's off (unavailable, or an error) goes when the next reply starts.
    const streaming = !!document.querySelector('.coach-session .coach-stop')
    if (!voice && streaming && !wasStreaming) say('')
    wasStreaming = streaming
    const actions = document.querySelector('.coach-session .coach-composer-actions')
    if (voice && actions && endButton.parentNode !== actions) {
      actions.append(voiceOrb, muteButton, endButton)
      // Moved, its loops started over at their base speed.
      orbShown = ''
    }
    paceVoiceOrb()
  }
  function showVoice() {
    const snapshot = voice.getSnapshot()
    const { status, muted, error, notice } = snapshot
    const on = VOICE_ON.includes(status)
    muteButton.setAttribute('aria-pressed', String(on && muted))
    say(
      error?.message ??
        notice ??
        parent.wspLiveVoice.endNote?.(snapshot) ??
        (status === 'connecting'
          ? 'Connecting voice…'
          : status === 'closing'
            ? 'Ending voice…'
            : ''),
    )
    document.documentElement.toggleAttribute('data-wsp-voice', on)
    if (on) return tailorVoice()
    const hadFocus = [muteButton, endButton].includes(document.activeElement)
    voiceUnsubscribe()
    voice = voiceUnsubscribe = null
    voiceOrb.remove()
    muteButton.remove()
    endButton.remove()
    const trigger = voiceTrigger()
    markVoice(trigger, !parent.wspLiveVoice.voiceUnavailable())
    if (hadFocus) trigger?.focus()
  }
  // Polls for a value; stops when the time is up or the student ends voice (no polling for
  // minutes after the orb is gone).
  const wait = (test, ms) =>
    new Promise((resolve, reject) => {
      const until = Date.now() + ms
      ;(function check() {
        const value = test()
        if (value) resolve(value)
        else if (!voice) reject(new Error('Voice ended.'))
        else if (Date.now() > until) reject(new Error('The Coach did not answer in time.'))
        else setTimeout(check, 100)
      })()
    })
  // The same onChange path dictation uses.
  const fill = (field, text) => {
    Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype, 'value').set.call(field, text)
    field.dispatchEvent(new Event('input', { bubbles: true }))
  }
  // One spoken (or typed) turn: sent from the composer, keeping any typed draft, and answered with
  // the Coach's reply as plain text.
  async function voiceTurn(said) {
    const last = (role) =>
      [...document.querySelectorAll(`.coach-session .coach-message[data-role="${role}"]`)].at(-1)
    await wait(() => !document.querySelector('.coach-session .coach-stop'), 120000)
    const draft = composerField()?.value ?? ''
    const before = last('user')
    let reply = null
    try {
      fill(composerField(), said)
      ;(
        await wait(() => {
          const send = composerSend()
          return send && !send.disabled && send
        }, 2000)
      ).click()
      // The answer to this message only: if the student opens another chat, voice says it couldn't
      // reach the Coach rather than that chat's answer.
      const asked = await wait(() => last('user') !== before && last('user'), 5000)
      reply = await wait(() => {
        if (!asked.isConnected) return 'gone'
        const answer = last('assistant')
        return (
          answer &&
          asked.compareDocumentPosition(answer) & Node.DOCUMENT_POSITION_FOLLOWING &&
          answer.dataset.status !== 'streaming' &&
          !document.querySelector('.coach-session .coach-stop') &&
          answer
        )
      }, 120000)
    } finally {
      // The draft comes back, ahead of anything typed meanwhile (not into another chat's field),
      // whether the turn went through or was cut off (voice ended, no answer in time). A turn that
      // never sent leaves the spoken words in the field: they give way to the draft.
      const field = composerField()
      const typed = field?.value.trim() ?? ''
      const rest = typed === said.trim() ? '' : typed
      const back = draft && rest ? `${draft} ${rest}` : draft || rest
      if (field && reply !== 'gone' && back !== field.value) fill(field, back)
    }
    return reply === 'gone'
      ? ''
      : (reply.querySelector('.coach-rich-text') ?? reply).innerText.trim()
  }
  function startVoice(trigger) {
    if (voice) return
    const live = parent !== window ? parent.wspLiveVoice : null
    const ready =
      !!live && typeof parent.RTCPeerConnection === 'function' && !live.voiceUnavailable()
    markVoice(trigger, ready)
    say(ready ? '' : VOICE_UNAVAILABLE)
    if (!ready) return
    voice = new live.LiveVoice({ mode: 'chat' })
    voice.setDelegate(voiceTurn)
    voiceUnsubscribe = voice.subscribe(showVoice)
    void voice.start()
    endButton.focus()
  }
  document.addEventListener(
    'click',
    (event) => {
      const trigger = event.target.closest?.('.coach-session [data-coach-voice-trigger]')
      if (!trigger) return
      // Never the Coach's own (removed) Gemini voice panel.
      event.preventDefault()
      event.stopImmediatePropagation()
      startVoice(trigger)
    },
    true,
  )
  document.addEventListener(
    'keydown',
    (event) => {
      if (
        !voice ||
        event.key !== 'Enter' ||
        event.shiftKey ||
        event.isComposing ||
        !event.target.matches?.('.coach-session .coach-composer-input')
      )
        return
      event.preventDefault()
      event.stopImmediatePropagation()
      const text = event.target.value
      if (
        !text.trim() ||
        !['listening', 'speaking', 'thinking'].includes(voice.getSnapshot().status)
      )
        return
      fill(event.target, '')
      voice.sendText(text)
    },
    true,
  )
  const originalFetch = window.fetch.bind(window)
  window.fetch = async (input, options) => {
    const url = new URL(input instanceof Request ? input.url : input, location.href)
    let chatTurn = false
    if (
      url.origin === location.origin &&
      /^\/api\/(?:coach(?:\/|$)|books(?:\/|$)|study-playlists(?:\/|$)|question-reports$)/.test(
        url.pathname,
      )
    ) {
      // A chat turn carries the student's progress summary from the host app (src/lib/coachContext.ts),
      // read through the same-origin parent; standalone, or if it fails, the turn goes without it.
      if (url.pathname === '/api/coach' && typeof options?.body === 'string') {
        try {
          const body = JSON.parse(options.body)
          chatTurn = body?.protocolVersion === 2
          const context =
            body?.protocolVersion === 2 && parent !== window
              ? await parent.wspCoachContext?.()
              : null
          if (typeof context === 'string' && context.length <= 3000)
            options = { ...options, body: JSON.stringify({ ...body, studentContext: context }) }
        } catch {
          /* Send the Coach's own request unchanged. */
        }
      }
      url.pathname = url.pathname.replace('/api/', '/coach-api/')
      input = input instanceof Request ? new Request(url, input) : url
    }
    const method = options?.method ?? (input instanceof Request ? input.method : 'GET')
    if (
      url.origin === location.origin &&
      method.toUpperCase() === 'POST' &&
      /^\/coach-api\/(?:coach(?:\/(?:title|note-cleanup|passage-summary))?|study-playlists\/generate|live\/(?:session|delegate))$/.test(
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
    const response = await originalFetch(input, options)
    // An answered Ask turn counts once for the owner's usage (src/lib/analytics.ts), never its text;
    // a failed try or a retry doesn't.
    if (chatTurn && response.ok)
      try {
        parent.wspTrackAI?.()
      } catch {
        /* Standalone, or a parent that isn't the app. */
      }
    return response
  }
  function closeHistory() {
    // A responsive reset belongs to the host's sidebar action, not the chat rail.
    // Preserve that host focus when the supplied close animation focuses its toggle.
    try {
      const active = parent.document.activeElement
      if (parent !== window && active !== window.frameElement && active?.focus)
        restoreHostFocus = active
    } catch {
      /* Standalone or cross-origin embeds keep their own focus. */
    }
    document.querySelector('.coach-history-close')?.click()
  }
  document.addEventListener('focusin', (event) => {
    if (
      !restoreHostFocus ||
      !event.target.matches('.coach-control-rail > button[aria-controls="coach-chat-list"]')
    )
      return
    const target = restoreHostFocus
    restoreHostFocus = null
    if (target.isConnected && parent.document.activeElement === window.frameElement)
      target.focus({ preventScroll: true })
  })
  document.addEventListener(
    'pointerdown',
    () => {
      restoreHostFocus = null
    },
    true,
  )
  document.addEventListener(
    'keydown',
    () => {
      restoreHostFocus = null
    },
    true,
  )
  // On a phone the composer stays one row until its words wrap; then the field takes the whole width
  // (data-wsp-tall, coach/embedded.css) until it's emptied, so it never flips back while typing.
  // It measures only while one row holds words, not on every streamed mutation.
  function fitComposer() {
    const composer = document.querySelector('.coach-session .coach-composer[data-compact="true"]')
    const field = composer?.querySelector('.coach-composer-input')
    if (!field) return
    // Dictating, the recorder takes the bar.
    if (field.value === '' || composer.querySelector('.speech-dictation-listening'))
      return composer.removeAttribute('data-wsp-tall')
    if (composer.hasAttribute('data-wsp-tall')) return
    const style = getComputedStyle(field)
    const lines =
      (field.scrollHeight - parseFloat(style.paddingTop) - parseFloat(style.paddingBottom)) /
      parseFloat(style.lineHeight)
    if (lines > 1.5) composer.setAttribute('data-wsp-tall', '')
  }
  document.addEventListener(
    'input',
    (event) => {
      if (event.target.matches?.('.coach-composer-input')) fitComposer()
    },
    true,
  )
  // The response menu opens below its answer, never flipped up over it. Where the composer, pinned at
  // the bottom, is in the way, the conversation scrolls up, before the first paint, to show the whole
  // menu above it: by what the menu lacks, but never so far that the menu's own button leaves the
  // top (in a short window the menu keeps the room there is and scrolls inside). To scroll into, the
  // conversation's end gains that room (coach/embedded.css). Closing puts the conversation back
  // where it was. Each menu is measured with the last one's room gone, so one opened from another
  // lands right too.
  let lifted = null // the conversation and how far it scrolled for the open menu
  function menuRoom() {
    const root = document.documentElement.style
    if (lifted) {
      lifted.session.scrollBy({ top: -lifted.by, behavior: 'instant' })
      root.removeProperty('--wsp-menu-room')
      lifted = null
    }
    const session = responseMenu?.closest('.coach-session')
    if (!session) return
    responseMenu.style.maxHeight = ''
    const box = (element) => element.getBoundingClientRect()
    const dock = session.querySelector('.coach-composer-dock')
    const menu = box(responseMenu)
    const short = menu.bottom - (dock ? box(dock).top : innerHeight)
    if (short <= 0) return
    // 16px: the fade at the conversation's top.
    const by = Math.min(
      short,
      Math.max(0, box(responseMenu.parentElement).top - box(session).top - 16),
    )
    // What a short conversation leaves empty above the composer, which room would only fill: of a
    // large room, the part that doesn't become scrolling (and a pixel, as these heights are rounded).
    root.setProperty('--wsp-menu-room', '9999px')
    const empty = Math.max(0, 9999 - (session.scrollHeight - session.clientHeight))
    root.setProperty('--wsp-menu-room', `${by + empty + 1}px`)
    if (by < short) {
      responseMenu.style.maxHeight = `${menu.height - short + by}px`
      responseMenu.style.overflowY = 'auto'
    }
    const from = session.scrollTop
    session.scrollBy({ top: by, behavior: 'instant' })
    lifted = { session, by: session.scrollTop - from }
  }
  // Once the Coach has settled in its new size (it goes back to the conversation's end).
  addEventListener('resize', () => responseMenu && frames().then(menuRoom))
  // A press outside the menu closes it. Its room stays until that press is over (a tap's click can
  // come a moment after the finger lifts), so what was pressed is still under the pointer.
  let pressed = false
  let pressEnd = 0
  const released = () => {
    clearTimeout(pressEnd)
    pressed = false
    if (!responseMenu) menuRoom()
  }
  document.addEventListener(
    'pointerdown',
    (event) => {
      if (event.button !== 0) return // a right-click may never end in pointerup
      pressed = true
      clearTimeout(pressEnd)
    },
    true,
  )
  document.addEventListener('pointerup', () => (pressEnd = setTimeout(released, 350)), true)
  document.addEventListener('pointercancel', released, true)
  document.addEventListener('click', () => setTimeout(released), true)
  addEventListener('blur', released)
  function tailorCoach() {
    if (hostView !== 'coach') return
    fitComposer()
    tailorRecorder()
    tailorVoice()
    if (!hostActive) stopActivity()
    const menu = document.querySelector('.coach-view .coach-response-menu')
    if (menu !== responseMenu) {
      responseMenu = menu
      if (menu || !pressed) menuRoom()
    }
    // Empty chat history should not take a third of the workspace on first entry.
    // Invoke the original close action once; later user choices remain in charge.
    if (hostView === 'coach' && !checkedInitialHistory) {
      const drawer = document.querySelector('.coach-history-drawer')
      if (drawer) {
        checkedInitialHistory = true
        if (
          drawer.querySelector('.coach-chat-list-empty') &&
          !drawer.querySelector('.coach-history-row')
        ) {
          historyPreference = false
          closeHistory()
        }
      } else if (document.querySelector('.coach-control-rail')) {
        checkedInitialHistory = true
        historyPreference = false
      }
    }
    // The supplied Coach resets history at its responsive breakpoint. A collapsed
    // outer navigation must not undo the student's explicit closed history choice.
    if (
      historyPreference === false &&
      document.querySelector('.coach-view')?.dataset.chatsOpen === 'true'
    ) {
      closeHistory()
    }
    const plan = document.querySelector('.coach-starters > button:first-child')
    if (plan) {
      if (plan.textContent !== 'Build a prep plan') plan.textContent = 'Build a prep plan'
      plan.value = `Build my ${interviewRole} interview prep plan.`
    }
    // The same words as the AI Coach start screen's list.
    const mock = document.querySelector('.coach-starters > button:nth-of-type(3)')
    if (mock && mock.textContent !== 'Run a mock interview')
      mock.textContent = 'Run a mock interview'
    const intro = document.querySelector('.coach-general-intro-full')
    const copy = `Work through ${interviewRole} questions, strengthen an answer, or plan your prep.`
    if (intro && intro.textContent !== copy) intro.textContent = copy
  }
  function synchronize() {
    const shell = document.querySelector('.app-shell[data-app-ready="true"]')
    if (!shell) return
    document.documentElement.dataset.embeddedView = desiredView
    document.documentElement.dataset.embeddedHost = hostView
    const button = document.querySelector(`.workspace-tab[data-view="${desiredView}"]`)
    if (button && !button.disabled && button.getAttribute('aria-current') !== 'page') button.click()
    if (desiredTheme && shell.dataset.theme !== desiredTheme)
      document.querySelector('.brand-row .theme-switch')?.click()
    tailorCoach()
    if (!ready && !revealPending) {
      // The generic shell can finish before Coach exists. Reveal only the usable
      // requested surface, after its initial history layout has been applied.
      const surfaceReady =
        hostView !== 'coach' ||
        document.querySelector('.coach-view .coach-composer, .coach-view [role="alert"]')
      if (!surfaceReady) return
      revealPending = true
      requestAnimationFrame(() =>
        requestAnimationFrame(() => {
          ready = true
          document.documentElement.dataset.embeddedReady = 'true'
          parent.postMessage({ type: 'wsp-coach-ready' }, location.origin)
        }),
      )
    }
  }
  window.addEventListener('message', (event) => {
    if (event.source !== parent || event.origin !== location.origin) return
    if (event.data?.type === 'wsp-coach-visibility' && typeof event.data.active === 'boolean') {
      hostActive = event.data.active
      if (!hostActive) stopActivity()
      return
    }
    if (event.data?.type === 'wsp-coach-navigate' && views.has(event.data.view)) {
      desiredView = hostView = event.data.view
      if (typeof event.data.role === 'string' && event.data.role.length <= 100)
        interviewRole = event.data.role
    } else if (event.data?.type === 'wsp-theme' && ['dark', 'light'].includes(event.data.theme))
      desiredTheme = event.data.theme
    else if (event.data?.type === 'wsp-coach-request') {
      // Ask, attach, a bank question, a saved chat (thread) or a chat's pin from the host app. The Coach (build-coach.mjs host
      // transform) takes it from here, or on mount if it isn't listening yet.
      const { kind, text, id, answerShown, pinned, files } = event.data.request ?? {}
      // Ask's files: what the Coach composer would stage (CoachLocalFileAttachment), at most three.
      const file = (f) =>
        typeof f?.name === 'string' &&
        f.name.length <= 120 &&
        typeof f.type === 'string' &&
        f.type.length <= 100 &&
        Number.isFinite(f.size) &&
        f.size >= 0 &&
        f.size <= 12288 &&
        typeof f.content === 'string' &&
        f.content.length <= 12288
      const request =
        kind === 'ask' && typeof text === 'string' && text.trim() && text.length <= 8000
          ? files === undefined
            ? { kind, text }
            : Array.isArray(files) && files.length <= 3 && files.every(file)
              ? {
                  kind,
                  text,
                  files: files.map(({ name, type, size, content }) => ({
                    name,
                    type,
                    size,
                    content,
                  })),
                }
              : null
          : kind === 'attach'
            ? { kind }
            : kind === 'question' &&
                typeof id === 'string' &&
                id.length <= 100 &&
                typeof answerShown === 'boolean'
              ? { kind, id, answerShown }
              : kind === 'thread' && typeof id === 'string' && id.length <= 100
                ? { kind, id }
                : kind === 'pin' &&
                    typeof id === 'string' &&
                    id.length <= 100 &&
                    typeof pinned === 'boolean'
                  ? { kind, id, pinned }
                  : null
      if (!request) return
      window.__wspCoachRequest = request
      document.dispatchEvent(new Event('wsp-coach-request'))
      return
    } else return
    synchronize()
  })
  window.addEventListener('pagehide', () => {
    // A destroyed iframe does not run React unmount effects. Reuse its explicit
    // stop controls while the document still owns the microphone and transport.
    stopActivity(true)
  })
  // The verified source renders plan, quiz, then mock in this fixed starter group.
  // Capture before React handles it so both entry points share the primary Mock flow, and plan and
  // quiz go out at once as the student's message (the host Ask path), never into the field.
  document.addEventListener(
    'click',
    (event) => {
      if (parent === window || hostView !== 'coach') return
      if (event.target.closest('.coach-control-rail > button[aria-controls="coach-chat-list"]'))
        historyPreference = true
      if (event.target.closest('.coach-history-close')) historyPreference = false
      const starter = event.target.closest('.coach-view .coach-starters > button')
      if (!starter) return
      event.preventDefault()
      event.stopImmediatePropagation()
      if (starter.matches(':nth-of-type(3)'))
        return parent.postMessage({ type: 'wsp-coach-start-mock' }, location.origin)
      window.__wspCoachRequest = { kind: 'ask', text: starter.value }
      document.dispatchEvent(new Event('wsp-coach-request'))
    },
    true,
  )
  // History is revealed by an explicit click, avoiding accidental hover previews.
  document.addEventListener(
    'pointermove',
    (event) => {
      if (
        hostView === 'coach' &&
        historyPreference === false &&
        event.target.closest('.coach-control-rail > button[aria-controls="coach-chat-list"]')
      )
        event.stopImmediatePropagation()
    },
    true,
  )
  document.addEventListener('DOMContentLoaded', () => {
    const observer = new MutationObserver(() => {
      if (!ready) synchronize()
      tailorCoach()
    })
    observer.observe(document.body, {
      childList: true,
      subtree: true,
      attributes: true,
      attributeFilter: ['data-app-ready', 'data-chats-open', 'data-state'],
    })
    document.addEventListener('click', (event) => {
      // A clicked Jump to latest keeps focus, and the Coach keeps a focused one showing even once
      // it's at the bottom; let it go, as in ChatGPT. Pressed from the keyboard it keeps focus.
      if (event.detail) event.target.closest('.coach-jump-latest')?.blur()
      const tab = event.target.closest('.workspace-tab[data-view]')
      if (tab && views.has(tab.dataset.view)) {
        desiredView = tab.dataset.view
        document.documentElement.dataset.embeddedView = desiredView
      }
    })
    synchronize()
  })
})()
