import assert from 'node:assert/strict'
import { mkdir } from 'node:fs/promises'
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
const origin = process.env.WSP_WORKSPACE_ORIGIN
if (!['localhost', '127.0.0.1', '[::1]'].includes(URL.parse(origin ?? '')?.hostname)) {
  console.error(
    'Set WSP_WORKSPACE_ORIGIN to a running local workspace, e.g. http://127.0.0.1:<spare port>',
  )
  process.exit(1)
}

// The AI Coach Chat composer inside the app (/ask): the recorder takes the whole bar with Cancel at
// its left, ChatGPT's waveform (faint Muted dots across the bar from the first frame, Ink marks once
// recorded), Send while dictating sends in one press (with the recognizer's late last phrase),
// Cancel puts the earlier draft back, and GPT-Live voice runs from the Coach's own voice button
// with the app's orb paced by its status, saving each delegated turn in the open chat. Speech, the
// mic (speech and silence by turns) and the Coach's answer stream are faked; GPT-Live is faked
// except one real, keyless start against the local gateway, which must say voice is unavailable.
// Screenshots and the recorder's frames (0, 0.5, 1.5, 3 and 6 s after it starts, in the Chat and
// the app's own composer on /coach) go to output/chat-composer/polish. No provider is contacted.
const source =
  process.env.WSP_RESUME_SOURCE || resolve(import.meta.dirname, '../.workspace-runtime/resume')
const { chromium } = await import(
  pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs'))
)
const output = resolve('output/chat-composer/polish')
await mkdir(output, { recursive: true })
const UNAVAILABLE = "Voice isn't available right now. You can keep typing."
const REPLY = '**EBITDA** is earnings before interest, taxes, depreciation and amortization.'

// Installed in every frame before its scripts (so before coach/embedded.js wraps them).
function fakes() {
  // The browser's recognizer: hears top.__heard while recording, and one late phrase after stop().
  // On the top window, since the Coach's dictation runs the app's recognizer there (coachVoice).
  top.__heard = ['What is EBITDA']
  top.__late = 'and how is it used'
  class Recognition extends EventTarget {
    start() {
      setTimeout(() => {
        this.onstart?.()
        for (const text of top.__heard) setTimeout(() => this.say(text), 150)
      }, 30)
    }
    say(text) {
      const result = [{ transcript: text, confidence: 0.9 }]
      result.isFinal = true
      const event = new Event('result')
      Object.assign(event, { resultIndex: 0, results: [result] })
      this.onresult?.(event)
      this.dispatchEvent(event)
    }
    stop() {
      setTimeout(() => {
        if (top.__late) this.say(top.__late)
        const event = new Event('end')
        this.onend?.(event)
        this.dispatchEvent(event)
      }, 300)
    }
    abort() {
      this.stop()
    }
  }
  window.SpeechRecognition = window.webkitSpeechRecognition = Recognition
  // A tone for the mic, so the waveform has a level: 0.6 s of silence, then speech (at a loudness
  // that wanders) and silence by turns (0.8 s and 0.6 s).
  navigator.mediaDevices.getUserMedia = async () => {
    const context = new AudioContext(),
      tone = context.createOscillator(),
      gain = context.createGain(),
      out = context.createMediaStreamDestination()
    tone.connect(gain).connect(out)
    gain.gain.value = 0
    const start = performance.now()
    setInterval(() => {
      const t = (performance.now() - start - 600) % 1400
      gain.gain.value = performance.now() - start > 600 && t < 800 ? 0.02 + 0.2 * Math.random() : 0
    }, 60)
    tone.start()
    await context.resume()
    return out.stream
  }
  // The Coach's answer stream, answering at once.
  window.__coachRequests = []
  const fetchOriginal = window.fetch.bind(window)
  window.fetch = async (input, options) => {
    const url = new URL(input instanceof Request ? input.url : input, location.href)
    if (url.pathname !== '/coach-api/coach' || options?.method !== 'POST')
      return fetchOriginal(input, options)
    const request = JSON.parse(options.body)
    window.__coachRequests.push(options.body)
    const encoder = new TextEncoder()
    const body = new ReadableStream({
      start(controller) {
        const push = (event) => controller.enqueue(encoder.encode(JSON.stringify(event) + '\n'))
        push({
          type: 'start',
          requestId: request.requestId,
          messageId: `synthetic-${window.__coachRequests.length}`,
        })
        setTimeout(() => {
          push({
            type: 'delta',
            text: '**EBITDA** is earnings before interest, taxes, depreciation and amortization.',
          })
          push({ type: 'done', finishReason: 'complete' })
          controller.close()
        }, 150)
      },
    })
    return new Response(body, { headers: { 'Content-Type': 'application/x-ndjson' } })
  }
}

// GPT-Live, driven by the check: it keeps the delegate and reports what the check sets.
function fakeVoice() {
  window.wspLiveVoice = {
    voiceUnavailable: () => false,
    LiveVoice: class {
      constructor(options) {
        window.__voice = this
        this.mode = options.mode
        this.listeners = new Set()
        this.snap = { status: 'idle', muted: false, error: null, notice: null, transcript: [] }
      }
      setDelegate(delegate) {
        this.delegate = delegate
      }
      subscribe(listener) {
        this.listeners.add(listener)
        return () => this.listeners.delete(listener)
      }
      getSnapshot() {
        return this.snap
      }
      set(patch) {
        this.snap = { ...this.snap, ...patch }
        this.listeners.forEach((listener) => listener())
      }
      start() {
        this.set({ status: 'connecting' })
      }
      setMuted(muted) {
        this.set({ muted })
      }
      sendText(text) {
        this.typed = this.delegate(text)
      }
      end() {
        this.set({ status: 'closing' })
        setTimeout(() => this.set({ status: 'ended' }), 100)
      }
    },
  }
}

const box = (locator) => locator.evaluate((el) => el.getBoundingClientRect().toJSON())
// The waveform as drawn: each CSS-px column's strongest alpha (0-255) and how tall its marks are.
const waveColumns = (canvas) =>
  canvas.evaluate(async (el) => {
    // Once a frame has been drawn.
    await new Promise((resolve) =>
      el.ownerDocument.defaultView.requestAnimationFrame(() =>
        el.ownerDocument.defaultView.requestAnimationFrame(resolve),
      ),
    )
    const ratio = el.width / el.clientWidth,
      { data } = el.getContext('2d').getImageData(0, 0, el.width, el.height),
      columns = []
    // How far a mark's color is from the canvas's Ink (the recorded marks' color), per channel.
    const g = el.ownerDocument.createElement('canvas').getContext('2d')
    g.fillStyle = getComputedStyle(el).getPropertyValue('--color-ink').trim()
    const ink = [1, 3, 5].map((i) => parseInt(g.fillStyle.slice(i, i + 2), 16))
    for (let x = 0; x < el.clientWidth; x++) {
      let a = 0,
        off = 0,
        top = Infinity,
        bottom = -1
      const px = Math.floor(x * ratio)
      for (let y = 0; y < el.height; y++) {
        const at = (y * el.width + px) * 4,
          alpha = data[at + 3]
        if (alpha > a) {
          a = alpha
          off = Math.max(...ink.map((c, i) => Math.abs(c - data[at + i])))
        }
        if (alpha > 40) {
          top = Math.min(top, y)
          bottom = y
        }
      }
      columns.push({ a, off, h: bottom < 0 ? 0 : (bottom - top + 1) / ratio })
    }
    return columns
  })
// Per 6px slot over [from, to) of the bar: its strongest column.
const slots = (columns, from, to) => {
  const out = []
  for (
    let x = Math.max(0, Math.round(from));
    x + 6 <= Math.min(columns.length, Math.round(to));
    x += 6
  )
    out.push(columns.slice(x, x + 6).reduce((m, c) => (c.a > m.a ? c : m)))
  return out
}
const DIM = 115,
  LIT = 200 // placeholder dots stay under DIM; recorded marks reach LIT
// From the first frame the whole bar is dim dots, apart from the few moments already heard.
async function assertPlaceholder(canvas, where) {
  const columns = await waveColumns(canvas)
  const rest = slots(columns, 20, columns.length - 40)
  const dim = rest.filter((c) => c.a > 0 && c.a <= DIM && c.h <= 4 && c.off > 24).length
  assert.ok(
    dim >= rest.length * 0.9,
    `${where}: dim placeholder dots across the bar from the start (${dim} of ${rest.length})`,
  )
}
// Seconds in: the right of the bar is recorded (Ink dots and bars), the left still faint on a
// wide bar, so it takes seconds to cross.
async function assertRecorded(canvas, seconds, where) {
  const columns = await waveColumns(canvas),
    w = columns.length
  const crossed = Math.min(w - 8, seconds * 100 - 60)
  const said = slots(columns, Math.max(20, w - crossed), w - 8)
  assert.ok(
    said.every((c) => c.a >= LIT),
    `${where}: every recorded mark is stronger than the placeholders (${said.map((c) => c.a)})`,
  )
  // Ink from the newest to the oldest: no mark fades to gray as it crosses.
  assert.ok(
    said.every((c) => c.off <= 24),
    `${where}: every recorded mark is Ink (${said.map((c) => c.off)})`,
  )
  assert.ok(
    said.some((c) => c.h >= 8) && said.some((c) => c.h <= 4),
    `${where}: bars where it was loud, dots where it was quiet (${said.map((c) => c.h)})`,
  )
  assert.ok(
    said.every((c) => c.h <= 44 - 2),
    `${where}: no bar clipped`,
  )
  if (w - crossed - 100 > 60) {
    const rest = slots(columns, 20, w - crossed - 100)
    assert.ok(
      rest.every((c) => c.a <= DIM),
      `${where}: the left of the bar is still dim ${seconds}s in`,
    )
  }
}
// The recorder 0, 0.5, 1.5, 3 and 6 s after it starts.
async function recorderFrames(page, canvas, clip, name) {
  const start = Date.now()
  for (const t of [0, 0.5, 1.5, 3, 6]) {
    await page.waitForTimeout(Math.max(0, start + t * 1000 - Date.now()))
    await clip.screenshot({ path: resolve(output, `${name}-t${String(t).replace('.', '_')}s.png`) })
    if (t === 3) await assertRecorded(canvas, 3, name)
  }
}
// A token's color as the browser computes it.
const token = (frame, name) =>
  frame.evaluate((name) => {
    const probe = document.body.appendChild(document.createElement('i'))
    probe.style.color = `var(${name})`
    const color = getComputedStyle(probe).color
    probe.remove()
    return color
  }, name)
const browser = await chromium.launch({
  headless: true,
  args: [
    '--use-fake-device-for-media-stream',
    '--use-fake-ui-for-media-stream',
    '--autoplay-policy=no-user-gesture-required',
  ],
})
try {
  const runs = [
    [320, 'light'],
    [320, 'dark'],
    [390, 'light'],
    [390, 'dark'],
    [430, 'light'],
    [430, 'dark'],
    [1440, 'light'],
    [1440, 'dark'],
    [390, 'light', 'reduce'],
  ]
  for (const [width, theme, reducedMotion = 'no-preference'] of runs) {
    const label = `${width}-${theme}${reducedMotion === 'reduce' ? '-reduced' : ''}`
    const shoot = width === 390 || width === 1440
    const context = await browser.newContext({ viewport: { width, height: 900 }, reducedMotion })
    await context.addInitScript((theme) => {
      try {
        localStorage.setItem('theme', theme)
      } catch {
        /* frames without storage */
      }
    }, theme)
    await context.addInitScript(fakes)
    // Only the real keyless voice start reaches the gateway; every other POST is stopped here.
    await context.route('**/*', (route) => {
      const request = route.request(),
        url = new URL(request.url())
      if (url.origin !== origin) return route.abort()
      if (request.method() === 'POST' && url.pathname !== '/coach-api/live/session')
        return route.abort()
      return route.continue()
    })
    const page = await context.newPage()
    const errors = []
    page.on('pageerror', (error) => errors.push(error.message))
    await page.goto(`${origin}/ask`)
    await page.locator('iframe[title="Coach workspace"]').waitFor()
    const frame = await (
      await page.locator('iframe[title="Coach workspace"]').elementHandle()
    ).contentFrame()
    await frame.locator('.coach-composer-input').first().waitFor()
    await frame.waitForFunction(
      (theme) =>
        document.querySelector('.app-shell')?.dataset.theme === theme &&
        document.documentElement.dataset.embeddedReady,
      theme,
    )
    const composer = frame.locator('.coach-session .coach-composer').first()
    const input = frame.locator('.coach-session .coach-composer-input').first()
    const send = frame.locator('.coach-session .coach-send').first()
    const trigger = frame.getByRole('button', { name: 'Start voice conversation', exact: true })
    const status = frame.locator('.wsp-voice-status')
    const noOverflow = async (where) => {
      assert.equal(
        await page.evaluate(() => document.documentElement.scrollWidth > innerWidth),
        false,
        `${label} ${where}: page overflow`,
      )
      assert.equal(
        await frame.evaluate(() => document.documentElement.scrollWidth > innerWidth),
        false,
        `${label} ${where}: frame overflow`,
      )
    }

    // Idle: the voice button is back, 44px, beside dictation and Send.
    assert.equal(await trigger.isVisible(), true, `${label}: voice button visible`)
    const triggerBox = await box(trigger)
    assert.ok(triggerBox.width >= 44 && triggerBox.height >= 44, `${label}: voice button 44px`)
    const idleHeight = (await box(composer)).height
    const idleActions = (await box(composer.locator('.coach-composer-actions'))).width
    if (shoot) await page.screenshot({ path: resolve(output, `idle-${label}.png`) })

    // Dictating: the recorder takes the whole bar and Stop has focus.
    await frame.getByRole('button', { name: 'Start dictation', exact: true }).click()
    const wave = frame.locator(
      '.coach-session .speech-dictation-listening[data-state="recording"] .wsp-composer-wave',
    )
    await wave.waitFor()
    await assertPlaceholder(wave, label)
    await page.waitForTimeout(400)
    for (const hidden of [
      '.coach-add-context',
      '.coach-composer-entry',
      '[data-coach-voice-trigger]',
    ])
      assert.equal(
        await composer.locator(hidden).isVisible(),
        false,
        `${label}: ${hidden} steps aside`,
      )
    const recorder = await composer.evaluate((el) => {
      const rect = (n) => el.querySelector(n).getBoundingClientRect()
      const style = getComputedStyle(el)
      const inner =
        el.getBoundingClientRect().width -
        parseFloat(style.paddingLeft) -
        parseFloat(style.paddingRight) -
        parseFloat(style.borderLeftWidth) -
        parseFloat(style.borderRightWidth)
      const gaps =
        2 * parseFloat(getComputedStyle(el.querySelector('.coach-composer-actions')).columnGap) +
        parseFloat(getComputedStyle(el.querySelector('.speech-dictation-listening')).columnGap)
      return {
        inner,
        gaps,
        cancel: rect('.wsp-dictation-cancel').toJSON(),
        wave: rect('.wsp-composer-wave').toJSON(),
        stop: rect('.speech-dictation-stop').toJSON(),
        send: rect('.coach-send').toJSON(),
        focus: document.activeElement?.getAttribute('aria-label'),
        sendDisabled: el.querySelector('.coach-send').disabled,
      }
    })
    assert.ok(
      recorder.wave.width >=
        recorder.inner -
          recorder.cancel.width -
          recorder.stop.width -
          recorder.send.width -
          recorder.gaps -
          2,
      `${label}: waveform fills the bar (${recorder.wave.width} of ${recorder.inner})`,
    )
    for (const control of ['cancel', 'stop', 'send'])
      assert.ok(
        recorder[control].width >= 44 && recorder[control].height >= 44,
        `${label}: ${control} 44px`,
      )
    assert.ok(
      recorder.cancel.right <= recorder.wave.left &&
        recorder.wave.right <= recorder.stop.left &&
        recorder.stop.right <= recorder.send.left,
      `${label}: Cancel, waveform, Stop, Send in order without overlap`,
    )
    assert.equal(
      await frame.getByRole('button', { name: 'Cancel dictation', exact: true }).count(),
      1,
      `${label}: Cancel is labelled`,
    )
    assert.equal(recorder.focus, 'Stop dictation', `${label}: Stop has focus`)
    assert.equal(recorder.sendDisabled, false, `${label}: Send ready while dictating`)
    assert.equal(
      (await box(composer)).height,
      idleHeight,
      `${label}: the bar keeps its height while dictating`,
    )
    await noOverflow('dictating')
    if (shoot || width === 320)
      await page.screenshot({ path: resolve(output, `dictating-${label}.png`) })

    // One press of Send stops, waits for the last phrase and sends it all.
    await send.click()
    await frame.waitForFunction(() => window.__coachRequests.length === 1)
    const sent = await frame.evaluate(() => window.__coachRequests[0])
    assert.ok(
      sent.includes('What is EBITDA and how is it used'),
      `${label}: sent with the late phrase`,
    )
    await frame
      .locator('.coach-message[data-role="user"]', { hasText: 'What is EBITDA and how is it used' })
      .waitFor()
    await frame
      .locator('.coach-message[data-role="assistant"]:not([data-status="streaming"])')
      .first()
      .waitFor()
    await frame.locator('.coach-session .coach-send').waitFor()

    // Nothing heard: Stop leaves Send as it was, and Send just stops and returns to the field.
    await frame.evaluate(() => {
      top.__heard = []
      top.__late = ''
    })
    for (const press of ['Stop dictation', 'Send']) {
      await frame.getByRole('button', { name: 'Start dictation', exact: true }).click()
      await frame
        .locator('.coach-session .speech-dictation-listening[data-state="recording"]')
        .waitFor()
      await frame
        .locator('.coach-session')
        .getByRole('button', { name: press, exact: true })
        .click()
      await frame
        .locator('.coach-session .speech-dictation-listening')
        .waitFor({ state: 'detached' })
      await page.waitForTimeout(700)
      assert.equal(
        await send.isDisabled(),
        true,
        `${label}: ${press} with nothing heard leaves Send disabled`,
      )
      assert.equal(
        await send.getAttribute('title'),
        'Enter a message before sending.',
        `${label}: Send's reason is back`,
      )
    }
    assert.equal(
      await frame.evaluate(() => window.__coachRequests.length),
      1,
      `${label}: nothing heard sends nothing`,
    )
    assert.equal(
      await input.evaluate((el) => el === document.activeElement),
      true,
      `${label}: Send with nothing heard returns to the field`,
    )

    // Cancel drops what was said (the late phrase too) and puts the earlier draft back exactly, a
    // draft or nothing, with the caret in the field; nothing is sent. At 1440 and 390 (motion on)
    // the first Cancel runs after the recorder's frames.
    await frame.evaluate(() => {
      top.__heard = ['What is EBITDA']
      top.__late = 'and how is it used'
    })
    const frames = shoot && reducedMotion !== 'reduce'
    for (const draft of ['My draft  ', '']) {
      await input.fill(draft)
      await frame.getByRole('button', { name: 'Start dictation', exact: true }).click()
      const wave = frame.locator('.coach-session .wsp-composer-wave')
      await wave.waitFor()
      if (frames && draft) await recorderFrames(page, wave, composer, `chat-recorder-${label}`)
      else await page.waitForTimeout(500)
      await frame.getByRole('button', { name: 'Cancel dictation', exact: true }).click()
      await frame
        .locator('.coach-session .speech-dictation-listening')
        .waitFor({ state: 'detached' })
      await frame.waitForFunction(() => !document.querySelector('.wsp-dictation-cancel'))
      await page.waitForTimeout(700)
      assert.equal(
        await input.inputValue(),
        draft,
        `${label}: Cancel puts back ${JSON.stringify(draft)}`,
      )
      assert.equal(
        await input.evaluate(
          (el) => el === document.activeElement && el.selectionStart === el.value.length,
        ),
        true,
        `${label}: Cancel returns to the field, caret at the end`,
      )
      assert.equal(await send.isDisabled(), !draft.trim(), `${label}: Send as the draft leaves it`)
    }
    assert.equal(
      await frame.evaluate(() => window.__coachRequests.length),
      1,
      `${label}: Cancel sends nothing`,
    )
    await input.fill('')

    // Voice, for real but keyless: the gateway says it isn't set up, and so does the status line.
    if (shoot && reducedMotion !== 'reduce') {
      await trigger.click()
      await frame.waitForFunction(
        (text) => document.querySelector('.wsp-voice-status')?.textContent === text,
        UNAVAILABLE,
        { timeout: 20000 },
      )
      assert.equal(
        await frame.locator('.coach-voice-panel').count(),
        0,
        `${label}: no Gemini panel`,
      )
      assert.equal(
        await trigger.getAttribute('aria-disabled'),
        'true',
        `${label}: unavailable voice is marked`,
      )
      // Read once its color transition has finished.
      const ink = (control) =>
        frame
          .locator(control)
          .first()
          .evaluate(async (el) => {
            await Promise.all(el.getAnimations().map((a) => a.finished))
            return getComputedStyle(el).color
          })
      assert.notEqual(
        await ink('.coach-session [data-coach-voice-trigger]'),
        await ink('.coach-session .coach-dictation'),
        `${label}: unavailable voice is dimmed`,
      )
      assert.equal(await trigger.isVisible(), true, `${label}: the voice button stays in place`)
      await noOverflow('voice unavailable')
      await page.screenshot({ path: resolve(output, `voice-unavailable-${label}.png`) })
    }

    // Voice, with GPT-Live faked.
    await page.evaluate(fakeVoice)
    await input.fill('My typed draft')
    // Dimmed (aria-disabled) after the keyless start, it still takes a press, which now finds voice ready.
    await trigger.click({ force: true })
    assert.equal(await page.evaluate(() => window.__voice.mode), 'chat')
    assert.equal(await status.textContent(), 'Connecting voice…', `${label}: connecting status`)
    const mute = frame.getByRole('button', { name: 'Mute microphone', exact: true })
    const end = frame.getByRole('button', { name: 'End voice', exact: true })
    for (const control of [mute, end]) {
      const b = await box(control)
      assert.ok(
        b.width === 44 && b.height === 44,
        `${label}: voice control 44px, like the bar's others`,
      )
    }
    // The app's orb, small in the pill and hidden from screen readers, paced by the voice's status.
    const orb = frame.locator('.coach-session .wsp-voice-orb')
    assert.equal(await orb.getAttribute('aria-hidden'), 'true', `${label}: the orb is aria-hidden`)
    const orbBox = await box(orb)
    assert.ok(orbBox.width === 30 && orbBox.height === 30, `${label}: the orb is 30px`)
    // updatePlaybackRate applies once the animation is ready.
    const orbPace = () =>
      orb.locator('.orb').evaluate(async (el) => {
        const animations = el.getAnimations({ subtree: true })
        await Promise.all(animations.map((a) => a.ready))
        return {
          state: el.className,
          rates: animations.map((a) => [a.effect.target === el ? 'orb' : 'cloud', a.playbackRate]),
        }
      })
    const paced = async (status, state, rate) => {
      await page.evaluate((status) => window.__voice.set({ status }), status)
      const pace = await orbPace()
      assert.equal(pace.state, `orb orb-${state}`, `${label}: ${status} shows the orb ${state}`)
      if (reducedMotion === 'reduce')
        assert.deepEqual(pace.rates, [], `${label}: the orb stands still under reduced motion`)
      else
        assert.deepEqual(
          pace.rates.find(([which]) => which === 'orb'),
          ['orb', rate],
          `${label}: ${status} paces the orb at ${rate}x`,
        )
    }
    assert.equal((await orbPace()).state, 'orb orb-thinking', `${label}: connecting thinks`)
    await paced('speaking', 'speaking', 2.9)
    await paced('thinking', 'thinking', 2)
    assert.equal(
      await end.evaluate((el) => el === document.activeElement),
      true,
      `${label}: End has focus`,
    )
    for (const hidden of ['Start dictation', 'Start voice conversation', 'Send'])
      assert.equal(
        await frame
          .locator('.coach-session')
          .getByRole('button', { name: hidden, exact: true })
          .isVisible(),
        false,
        `${label}: ${hidden} gives way to voice`,
      )
    await paced('listening', 'listening', 1)
    assert.equal(await status.textContent(), '', `${label}: no status while live`)
    // The orb's 44px slot, Mute and End take the room of dictation, voice and Send, so the field
    // keeps its width.
    assert.ok(
      Math.abs((await box(composer.locator('.coach-composer-actions'))).width - idleActions) <= 1,
      `${label}: the controls take their idle room in voice`,
    )
    assert.equal(
      await end.evaluate((el) => getComputedStyle(el).backgroundColor),
      await token(frame, '--embedded-composer-ink'),
      `${label}: End is solid Ink`,
    )
    await noOverflow('voice')
    if (shoot) await page.screenshot({ path: resolve(output, `voice-live-${label}.png`) })
    if (shoot) {
      await page.evaluate(() => window.__voice.set({ status: 'speaking' }))
      await composer.screenshot({ path: resolve(output, `voice-speaking-bar-${label}.png`) })
      await page.evaluate(() => window.__voice.set({ status: 'listening' }))
    }
    // A spoken turn GPT-Live hands over is saved in the chat, and its answer comes back as plain text.
    const answer = await page.evaluate(() => window.__voice.delegate('What is enterprise value'))
    assert.equal(
      answer,
      REPLY.replaceAll('**', ''),
      `${label}: delegate returns the reply without markdown`,
    )
    await frame
      .locator('.coach-message[data-role="user"]', { hasText: 'What is enterprise value' })
      .waitFor()
    assert.ok(
      (await frame.evaluate(() => window.__coachRequests.at(-1))).includes(
        'What is enterprise value',
      ),
    )
    assert.equal(await input.inputValue(), 'My typed draft', `${label}: the typed draft is kept`)
    // Typed while voice is on: Enter speaks it through the same path.
    await input.fill('Walk me through a DCF')
    await input.press('Enter')
    assert.equal(
      await page.evaluate(() => window.__voice.typed.then((reply) => reply)),
      REPLY.replaceAll('**', ''),
    )
    await frame
      .locator('.coach-message[data-role="user"]', { hasText: 'Walk me through a DCF' })
      .waitFor()
    await mute.click()
    assert.equal(await mute.getAttribute('aria-pressed'), 'true', `${label}: muted`)
    await page.mouse.move(0, 0)
    await page.waitForTimeout(200)
    assert.equal(
      await mute.evaluate((el) => getComputedStyle(el).backgroundColor),
      await token(frame, '--embedded-mic-off'),
      `${label}: muted is solid red (the app's Weak)`,
    )
    if (shoot) await page.screenshot({ path: resolve(output, `voice-muted-${label}.png`) })
    await mute.click()
    assert.equal(await mute.getAttribute('aria-pressed'), 'false', `${label}: unmuted`)
    await end.click()
    assert.equal(await status.textContent(), 'Ending voice…')
    await trigger.waitFor()
    assert.equal(
      await trigger.evaluate((el) => el === document.activeElement),
      true,
      `${label}: End returns focus to the voice button`,
    )
    assert.equal(await mute.count(), 0)
    // A failure says so, and voice gives way to the composer.
    await trigger.click()
    await page.evaluate(
      (message) => window.__voice.set({ status: 'error', error: { code: 'network', message } }),
      "Couldn't reach voice. Check your connection and try again.",
    )
    assert.equal(
      await status.textContent(),
      "Couldn't reach voice. Check your connection and try again.",
      `${label}: error status`,
    )
    assert.equal(await trigger.isVisible(), true)
    assert.equal(await send.isVisible(), true)

    // The app's own composer (the AI Coach start, /coach) draws the same recorder.
    if (shoot) {
      await page.goto(`${origin}/coach`)
      await page.getByRole('button', { name: 'Start dictation', exact: true }).first().click()
      const appWave = page.locator('canvas.wsp-composer-wave')
      await appWave.waitFor()
      await assertPlaceholder(appWave, `${label} app composer`)
      const appComposer = page.locator('.wsp-ai-composer').filter({ has: appWave })
      if (width === 1440 && reducedMotion !== 'reduce')
        await recorderFrames(page, appWave, appComposer, `app-recorder-${label}`)
      else {
        await page.waitForTimeout(3000)
        await assertRecorded(appWave, 3, `${label} app composer`)
        await appComposer.screenshot({ path: resolve(output, `app-recorder-${label}-t3s.png`) })
      }
      await page.screenshot({ path: resolve(output, `app-dictating-${label}.png`) })
      await page.getByRole('button', { name: 'Cancel dictation', exact: true }).click()
      await appWave.waitFor({ state: 'detached' })
    }

    assert.deepEqual(errors, [], `${label}: no page errors`)
    console.log(
      JSON.stringify({
        label,
        wave: Math.round(recorder.wave.width),
        bar: Math.round(recorder.inner),
      }),
    )
    await context.close()
  }
  console.log(
    'PASS: Chat composer in /ask at 320/390/430/1440, light and dark, plus reduced motion: the recorder fills the bar with Cancel and the waveform (44px Cancel, Stop and Send, Stop focused, no overflow); faint Muted placeholder dots across the bar from the first frame, Ink dots and bars once recorded (none fading as it crosses), the left still dim seconds in (also in the app composer on /coach); one Send press sends what was heard including the late phrase, nothing heard sends nothing and keeps Send disabled; Cancel restores the earlier draft exactly (or empty) and sends nothing; keyless GPT-Live says voice is unavailable; faked GPT-Live shows the 30px aria-hidden orb paced per status (static under reduced motion), 44px Mute (Weak red when off) and solid Ink End with the field at its idle width, the connecting and error lines, saves delegated and typed turns in the chat, keeps the draft, and End returns focus. No provider request.',
  )
} finally {
  await browser.close()
}
