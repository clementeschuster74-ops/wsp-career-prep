// The Resume Coach's voice is the AI Coach's (wsp-voice.mjs): GPT-Live through the gateway, its orb,
// and each turn run as a Coach message. Isolated browser with a synthetic microphone, WebRTC peer and
// Coach reply; never accesses a microphone or provider.
import assert from 'node:assert/strict'
import { pathToFileURL } from 'node:url'
import { resolve } from 'node:path'
import { mkdir } from 'node:fs/promises'
const origin = process.env.WSP_WORKSPACE_ORIGIN
if (!['localhost', '127.0.0.1', '[::1]'].includes(URL.parse(origin ?? '')?.hostname)) {
  console.error(
    'Set WSP_WORKSPACE_ORIGIN to a running local workspace, e.g. http://127.0.0.1:<spare port>',
  )
  process.exit(1)
}

const source =
  process.env.WSP_RESUME_SOURCE || resolve(import.meta.dirname, '../.workspace-runtime/resume')
const { chromium } = await import(
  pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs'))
)
const browser = await chromium.launch({ headless: true })
const failures = []
const check = (condition, message) => {
  if (!condition) {
    failures.push(message)
    console.error(`FAIL: ${message}`)
  }
}
try {
  const context = await browser.newContext({ viewport: { width: 1366, height: 1000 } })
  await context.addInitScript(() => {
    const state = (window.__voiceCheck = {
      requests: 0,
      tracks: [],
      peers: [],
      audio: [],
      sent: [],
      pending: null,
      hold: true,
    })
    Object.defineProperty(navigator, 'mediaDevices', {
      value: {
        getUserMedia: async () => {
          state.requests++
          const track = {
            enabled: true,
            stopped: false,
            stop() {
              this.stopped = true
            },
          }
          state.tracks.push(track)
          const stream = { getTracks: () => [track], getAudioTracks: () => [track] }
          if (state.hold)
            return new Promise((resolve) => {
              state.pending = () => {
                state.pending = null
                resolve(stream)
              }
            })
          return stream
        },
      },
      configurable: true,
    })
    window.AudioContext = class {
      constructor() {
        this.state = 'running'
        state.audio.push(this)
      }
      createAnalyser() {
        return {
          getFloatTimeDomainData(samples) {
            samples.fill(0)
          },
        }
      }
      createMediaStreamSource() {
        return { connect() {} }
      }
      async resume() {}
      async close() {
        this.state = 'closed'
      }
    }
    // GPT-Live's side: the session starts once the answer is set and closes on session.close.
    window.RTCPeerConnection = class extends EventTarget {
      constructor() {
        super()
        this.iceGatheringState = 'complete'
        this.closed = false
        state.peers.push(this)
      }
      addTrack() {}
      createDataChannel() {
        const channel = (this.channel = Object.assign(new EventTarget(), {
          readyState: 'connecting',
        }))
        channel.send = (data) => {
          const event = JSON.parse(data)
          state.sent.push(event)
          if (event.type === 'session.close')
            queueMicrotask(() => this.emit({ type: 'session.closed', usage: { seconds: 1 } }))
        }
        channel.close = () => {
          if (channel.readyState === 'closed') return
          channel.readyState = 'closed'
          queueMicrotask(() => channel.dispatchEvent(new Event('close')))
        }
        return channel
      }
      async createOffer() {
        return { type: 'offer', sdp: 'v=0 synthetic' }
      }
      async setLocalDescription(description) {
        this.localDescription = description
      }
      async setRemoteDescription() {
        this.channel.readyState = 'open'
        queueMicrotask(() => this.emit({ type: 'session.started' }))
      }
      emit(event) {
        if (this.channel.readyState === 'open')
          this.channel.dispatchEvent(new MessageEvent('message', { data: JSON.stringify(event) }))
      }
      close() {
        this.closed = true
        this.channel?.close()
      }
    }
  })
  let sessionCalls = 0,
    modes = [],
    plasmaRequests = 0
  await context.route('**/*', async (route) => {
    const url = new URL(route.request().url())
    if (url.origin !== origin) return route.abort()
    if (url.pathname.endsWith('/voice-orb.bundle.js')) plasmaRequests++
    if (url.pathname === '/api/bootstrap') {
      const response = await route.fetch()
      const body = await response.json()
      body.ai = {
        ...body.ai,
        configured: true,
        renderer: { ...body.ai?.renderer, available: true },
      }
      return route.fulfill({ response, json: body })
    }
    if (url.pathname === '/coach-api/live/session') {
      sessionCalls++
      modes.push(route.request().postDataJSON().mode)
      return route.fulfill({
        status: 201,
        json: {
          session: { id: 'live_synthetic' },
          transport: { type: 'webrtc', sdp: 'v=0 answer' },
        },
      })
    }
    if (url.pathname === '/api/coach-run/start')
      return route.fulfill({ json: { state: 'complete', reply: 'Lead with the **deal size**.' } })
    if (url.pathname.startsWith('/api/') || url.pathname.startsWith('/coach-api/'))
      return route.fulfill({
        status: 503,
        json: { error: { message: 'Provider requests disabled in voice regression.' } },
      })
    return route.continue()
  })
  const page = await context.newPage()
  const errors = []
  page.on('pageerror', (error) => errors.push(error.message))
  await page.goto(`${origin}/WSP%20Interview%20Prep.html#/resume-builder`)
  const frame = page.frameLocator('iframe[title="Resume Builder workspace"]')
  await frame.locator('#startup-status').waitFor({ state: 'hidden', timeout: 30000 })
  const app = page.frames().find((item) => item.url().includes('/resume-builder/'))
  await frame.locator('[data-library-open]').first().click()
  await frame.locator('#tab-ai').click()
  const input = frame.locator('#coach-input')
  await input.fill('Synthetic unsent draft stays here.')
  await mkdir(resolve('output/playwright'), { recursive: true })
  const capture = async (name) => {
    for (const theme of ['light', 'dark']) {
      await page.setViewportSize({ width: 1200, height: 1000 })
      const expand = page.getByRole('button', { name: 'Expand sidebar', exact: true })
      if (await expand.isVisible()) await expand.click()
      await page.locator('.sidebar-frame[data-resizing="false"]').waitFor()
      // The theme switch lives in the sidebar's profile card.
      await page.getByRole('button', { name: /profile and settings$/ }).click()
      const themeSwitch = page.getByRole('switch', { name: 'Dark theme' })
      if (((await themeSwitch.getAttribute('aria-checked')) === 'true') !== (theme === 'dark'))
        await themeSwitch.click()
      await page.keyboard.press('Escape')
      await themeSwitch.waitFor({ state: 'detached' })
      await frame.locator(`html[data-wsp-theme="${theme}"]`).waitFor()
      for (const width of [1200, 390]) {
        if (width === 390)
          await page.getByRole('button', { name: 'Collapse sidebar', exact: true }).click()
        await page.locator('.sidebar-frame[data-resizing="false"]').waitFor()
        await page.setViewportSize({ width, height: 1000 })
        await frame
          .locator('body')
          .evaluate(
            () =>
              new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve))),
          )
        await page.screenshot({
          path: resolve(`output/playwright/voice-${name}-${width}-${theme}.png`),
          animations: 'disabled',
        })
        check(
          await frame
            .locator('body')
            .evaluate(() => document.documentElement.scrollWidth <= innerWidth),
          `${name} ${width}px ${theme} has no horizontal page overflow`,
        )
      }
    }
    await page.setViewportSize({ width: 1366, height: 1000 })
    const expand = page.getByRole('button', { name: 'Expand sidebar', exact: true })
    if (await expand.isVisible()) await expand.click()
    await page.locator('.sidebar-frame[data-resizing="false"]').waitFor()
  }
  const state = () =>
    frame.locator('body').evaluate(() => ({
      requests: __voiceCheck.requests,
      peers: __voiceCheck.peers.map((peer) => peer.closed),
      tracks: __voiceCheck.tracks.map((track) => ({
        enabled: track.enabled,
        stopped: track.stopped,
      })),
      audio: __voiceCheck.audio.map((audio) => audio.state),
      sent: __voiceCheck.sent,
    }))
  const said = (delegation) =>
    app
      .waitForFunction(
        (id) =>
          __voiceCheck.sent.find(
            (event) => event.type === 'session.commentary.append' && event.delegation_id === id,
          ),
        delegation,
      )
      .then((handle) => handle.jsonValue())
  let snapshot = await state()
  check(
    snapshot.requests === 0 &&
      snapshot.peers.length === 0 &&
      snapshot.audio.length === 0 &&
      sessionCalls === 0,
    'Voice stays off before explicit activation',
  )
  check(
    !(await frame.locator('#coach-live-session').isVisible()),
    'Idle orb is hidden and the text composer is the default',
  )
  check(
    await frame.locator('#coach-mic + #coach-live').isVisible(),
    'Voice sits after Dictate, as in the AI Coach composer',
  )
  await capture('default-off')
  await frame.locator('#coach-live').click()
  await frame.locator('#coach-live-end').waitFor({ state: 'visible' })
  check(
    await frame.locator('#coach-live-session').isVisible(),
    'Voice activation reveals its orb and pending controls',
  )
  await frame.locator('#coach-live-mute').click()
  await frame.locator('body').evaluate(() => __voiceCheck.pending())
  await frame.locator('#coach-live-label').filter({ hasText: 'Microphone muted' }).waitFor()
  snapshot = await state()
  check(
    snapshot.tracks[0].enabled === false,
    'Mute during permission startup applies to the late-acquired track',
  )
  check(
    (await frame.locator('#coach-live-mute').getAttribute('aria-label')) === 'Unmute microphone',
    'Muted control exposes its correct accessible action',
  )
  check(
    sessionCalls === 1 && modes[0] === 'resume',
    'Voice starts one GPT-Live session in the Resume Coach relay mode',
  )
  await capture('live-muted')
  await frame.locator('#coach-live-mute').click()
  check((await state()).tracks[0].enabled, 'Unmute enables the existing microphone track')
  check(
    (await frame.locator('#coach-live-mute').getAttribute('aria-label')) === 'Mute microphone',
    'Unmuted control exposes its correct accessible action',
  )
  check(
    (await frame.locator('.voice-orb > .orb.orb-listening > .orb-cloud').count()) === 3 &&
      plasmaRequests === 0,
    'The orb is the AI Coach orb, listening; no WebGL orb loads',
  )
  await frame.locator('body').evaluate(() => {
    const peer = __voiceCheck.peers.at(-1)
    peer.emit({ type: 'session.input_transcript.delta', delta: 'How should I show deal size?' })
    peer.emit({ type: 'session.delegation.created', delegation: { id: 'd1' } })
  })
  check(
    (await said('d1')).content === 'Lead with the deal size.',
    'A spoken turn is answered by the Coach and said as written, without markdown',
  )
  const thread = frame.locator('#coach-messages')
  check(
    (await thread.getByText('How should I show deal size?').isVisible()) &&
      (await thread.getByText('deal size', { exact: true }).isVisible()),
    'The spoken turn and the Coach reply join the saved chat',
  )
  check(
    (await input.inputValue()) === 'Synthetic unsent draft stays here.',
    'Voice controls preserve the text draft',
  )
  await frame.locator('#coach-live-end').click()
  await frame.locator('#coach-live').waitFor({ state: 'visible' })
  snapshot = await state()
  check(
    snapshot.sent.some((event) => event.type === 'session.close'),
    'End closes the GPT-Live session gracefully',
  )
  check(
    snapshot.tracks.every((track) => track.stopped) &&
      snapshot.audio.every((value) => value === 'closed') &&
      snapshot.peers.every(Boolean),
    'End releases the microphone, audio and peer',
  )
  check(
    !(await frame.locator('#coach-live-session').isVisible()),
    'End hides the orb and restores the text composer',
  )
  check(
    (await input.inputValue()) === 'Synthetic unsent draft stays here.',
    'End preserves the unsent draft',
  )
  await capture('ended')
  await frame.locator('body').evaluate(() => {
    __voiceCheck.hold = false
  })
  await frame.locator('#coach-live').click()
  await frame
    .locator('#coach-live-label')
    .filter({ hasText: /^Listening$/ })
    .waitFor()
  snapshot = await state()
  check(
    snapshot.requests === 2 &&
      sessionCalls === 2 &&
      snapshot.tracks[1].enabled &&
      !snapshot.tracks[1].stopped,
    'Voice after End creates a fresh usable session',
  )
  await input.fill('Make it shorter.')
  await input.press('Enter')
  check(
    (await said(null)).content === 'Lead with the deal size.' && (await input.inputValue()) === '',
    'Typing while voice is on runs a Coach turn and voice says the reply',
  )
  await input.fill('Synthetic unsent draft stays here.')
  await page.getByRole('button', { name: 'Home', exact: true }).click()
  await page.locator('main h1').first().waitFor()
  snapshot = await state()
  check(
    snapshot.tracks.every((track) => track.stopped) &&
      snapshot.audio.every((value) => value === 'closed') &&
      snapshot.peers.every(Boolean),
    'Sidebar navigation releases all voice resources',
  )
  await page.getByRole('button', { name: 'Resume Builder', exact: true }).click()
  check(
    (await input.isVisible()) &&
      (await input.inputValue()) === 'Synthetic unsent draft stays here.',
    'Returning to Resume Builder preserves the text composer and draft',
  )
  check(
    (await state()).requests === 2 &&
      sessionCalls === 2 &&
      !(await frame.locator('#coach-live-session').isVisible()),
    'Returning to Resume Builder never restarts voice automatically',
  )
  check(errors.length === 0, `No browser exceptions: ${errors.join('; ')}`)
  assert.deepEqual(failures, [], 'Voice lifecycle regression failures')
  console.log(
    'PASS: default-off, Voice after Dictate, resume relay mode, pending-permission mute, AI Coach orb, spoken and typed turns through the Coach, graceful End, fresh restart, navigation cleanup. Synthetic audio, peer and provider only.',
  )
} finally {
  await browser.close()
}
