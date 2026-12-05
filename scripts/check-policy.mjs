// The page security policy must not break a page, an embedded tool, fonts or voice. Opens every page
// of a running workspace in a real browser, light and dark, phone and desktop, and fails on:
// - a policy violation in the app page or any embedded frame (the Coach, the Resume Builder),
// - an embedded tool that does not finish opening,
// - a font family the app names that does not load,
// - a voice step the policy stops: a spoken line (a sound the server sends, played from memory),
//   dictation (microphone, recorder, the transcribe route) and GPT-Live's browser side (microphone,
//   peer connection, the gateway's live session route), in the app page and in the Resume Builder,
// - an injected script that runs (the policy is only reporting, or gone).
// The microphone is the browser's test device playing a sound made here, and every voice reply is
// made up here: no provider is called.
// Usage: WSP_WORKSPACE_ORIGIN=http://127.0.0.1:<spare port> node scripts/check-policy.mjs
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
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

const PAGES = [
  '/',
  '/home',
  '/home/test',
  '/home/achievements',
  '/path',
  '/questions',
  '/questions/ACC-1',
  '/questions?list=teasers',
  '/sessions',
  '/sessions/bh-s-2',
  '/mock-interviews/new',
  '/books',
  '/practice-tools',
  '/paper-lbo',
  '/applications',
  '/coach',
  '/ask',
  '/resume-builder',
  '/networking',
]
const EMBEDDED = ['/ask', '/resume-builder', '/networking']
const FAMILIES = ['16px Inter', '800 16px Nunito']

// A mono 16-bit sound: `level(seconds)` gives each sample, -1 to 1.
const sound = (rate, seconds, level = () => 0) => {
  const samples = Math.round(rate * seconds)
  const bytes = Buffer.alloc(44 + samples * 2)
  bytes.write('RIFF', 0)
  bytes.writeUInt32LE(36 + samples * 2, 4)
  bytes.write('WAVEfmt ', 8)
  bytes.writeUInt32LE(16, 16)
  bytes.writeUInt16LE(1, 20)
  bytes.writeUInt16LE(1, 22)
  bytes.writeUInt32LE(rate, 24)
  bytes.writeUInt32LE(rate * 2, 28)
  bytes.writeUInt16LE(2, 32)
  bytes.writeUInt16LE(16, 34)
  bytes.write('data', 36)
  bytes.writeUInt32LE(samples * 2, 40)
  for (let i = 0; i < samples; i++)
    bytes.writeInt16LE(Math.round(32767 * level(i / rate)), 44 + i * 2)
  return bytes
}
// A tenth of a second of silence, as the spoken-line route would send a sound.
const wav = sound(8000, 0.1)
// What the test microphone hears, over and over: a steady voice-like sound (a gliding pitch with
// overtones, rising and falling four times a second). The browser's own test sound is a short beep
// twice a second, which dictation, listening ten times a second for speech, can miss altogether.
const voice = join(mkdtempSync(join(tmpdir(), 'wsp-policy-')), 'voice.wav')
let pitch = 0
writeFileSync(
  voice,
  sound(48000, 3, (t) => {
    pitch += (2 * Math.PI * (160 + 60 * Math.sin(2 * Math.PI * 3 * t))) / 48000
    const tone = Math.sin(pitch) + 0.5 * Math.sin(2 * pitch) + 0.3 * Math.sin(3 * pitch)
    return 0.27 * tone * (0.6 + 0.4 * Math.sin(2 * Math.PI * 4 * t))
  }),
)
const failures = []
const fail = (message) => {
  failures.push(message)
  console.error(`FAIL: ${message}`)
}
const browser = await chromium.launch({
  headless: true,
  args: [
    '--use-fake-device-for-media-stream',
    '--use-fake-ui-for-media-stream',
    `--use-file-for-fake-audio-capture=${voice}`,
    '--autoplay-policy=no-user-gesture-required',
  ],
})

// The browser side of a GPT-Live start, as src/lib/liveVoice.ts does it, in a page or a frame.
const liveVoice = () =>
  (async () => {
    const mic = await navigator.mediaDevices.getUserMedia({ audio: true })
    const peer = new RTCPeerConnection()
    for (const track of mic.getAudioTracks()) peer.addTrack(track, mic)
    peer.createDataChannel('oai-events')
    await peer.setLocalDescription(await peer.createOffer())
    const audio = new Audio()
    audio.srcObject = mic
    const offer = peer.localDescription.sdp.includes('m=audio')
    // An empty request: the gateway refuses it itself, so no provider is asked.
    const session = await fetch('/coach-api/live/session', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: '{}',
    }).then(
      (response) => response.status,
      (error) => String(error),
    )
    mic.getTracks().forEach((track) => track.stop())
    peer.close()
    return { offer, session }
  })().catch((error) => ({ error: String(error) }))

try {
  for (const [theme, viewport] of [
    ['light', { width: 1280, height: 800 }],
    ['dark', { width: 390, height: 844 }],
  ]) {
    const label = `${theme} ${viewport.width}px`
    const context = await browser.newContext({ viewport, permissions: ['microphone'] })
    await context.addInitScript((theme) => {
      // Every frame reports its own violations.
      document.addEventListener('securitypolicyviolation', (event) =>
        console.log(
          'POLICY ' +
            JSON.stringify({
              page: location.pathname,
              directive: event.effectiveDirective,
              blocked: event.blockedURI.slice(0, 120),
              enforced: event.disposition === 'enforce',
            }),
        ),
      )
      if (window === top) {
        localStorage.setItem('theme', theme)
        localStorage.setItem('role', 'Investment Banking')
        if (location.pathname !== '/') sessionStorage.setItem('welcomed', '1')
      }
    }, theme)
    // Voice as a server with a provider key answers it.
    await context.route('**/api/voice/status', (route) => route.fulfill({ json: { voice: true } }))
    let pieces = 0 // Recorded pieces the composer sent to be transcribed.
    await context.route('**/api/voice/transcribe', (route) => {
      pieces++
      return route.fulfill({ json: { text: 'Synthetic dictation' } })
    })
    await context.route('**/api/voice', (route) =>
      route.fulfill({ contentType: 'audio/wav', body: wav }),
    )
    const page = await context.newPage()
    const violations = new Set()
    let expectViolation = false
    page.on('console', (message) => {
      const text = message.text()
      if (expectViolation) {
        if (text.startsWith('POLICY ')) expectViolation = text
      } else if (text.startsWith('POLICY ')) violations.add(text.slice(7))
      else if (/Content Security Policy|Permissions policy violation/i.test(text))
        violations.add(text.slice(0, 240))
    })
    page.on('pageerror', (error) => fail(`${label}: page error: ${error.message.slice(0, 200)}`))

    for (const path of PAGES) {
      const response = await page.goto(origin + path, { waitUntil: 'load' })
      if (response.status() !== 200) fail(`${label} ${path}: status ${response.status()}`)
      if (!response.headers()['content-security-policy']?.includes('script-src'))
        fail(`${label} ${path}: the page came without an enforced policy`)
      await page.locator('#root > *').first().waitFor()
      if (EMBEDDED.includes(path)) {
        // The tool's frame finished its handshake: no loading or "not connected" cover is left.
        const opened = await page
          .waitForFunction(
            () =>
              document.querySelector('section:not([inert]) iframe') &&
              !document.querySelector(
                'section:not([inert])[data-loading], section.resume-workspace:not([inert]) [role="status"]',
              ),
            null,
            { timeout: 30_000 },
          )
          .catch(() => null)
        if (!opened) fail(`${label} ${path}: the embedded tool did not finish opening`)
        // The Coach's fonts wait for its script (scripts/split-coach.mjs): they must not wait forever.
        const coach = page.frames().find((frame) => frame.url().startsWith(`${origin}/coach/`))
        const text = await coach?.evaluate(() =>
          document.fonts.load('16px InterVariable').then(
            (faces) => faces.some((face) => face.status === 'loaded'),
            () => false,
          ),
        )
        if (text === false) fail(`${label} ${path}: the Coach's text font did not load`)
      }
      await page.waitForTimeout(1500)
    }

    // Fonts: each family the app names loads.
    await page.goto(`${origin}/home`, { waitUntil: 'load' })
    for (const family of FAMILIES) {
      const loaded = await page.evaluate(
        (family) =>
          document.fonts.load(family).then(
            (faces) => faces.some((face) => face.status === 'loaded'),
            () => false,
          ),
        family,
      )
      if (!loaded) fail(`${label}: the font "${family}" did not load`)
    }

    // Voice, spoken line: the sound the server sends plays from memory, as openaiVoice.ts plays it.
    const spoken = await page.evaluate(async () => {
      const response = await fetch('/api/voice', { method: 'POST', body: '{"text":"check"}' })
      const audio = new Audio(URL.createObjectURL(await response.blob()))
      const done = new Promise((resolve) => {
        audio.onended = () => resolve('played')
        audio.onerror = () => resolve('failed')
        setTimeout(() => resolve('timed out'), 5000)
      })
      await audio.play().catch((error) => String(error))
      return done
    })
    if (spoken !== 'played') fail(`${label}: a spoken line ${spoken}`)

    // Voice, dictation, through the real composer: microphone, recorder, the transcribe route.
    await page.goto(`${origin}/sessions/bh-s-2`, { waitUntil: 'load' })
    const input = page.getByRole('textbox', { name: 'Your response', exact: true })
    await input.waitFor()
    await page.getByRole('button', { name: 'Start dictation', exact: true }).click()
    const stop = page.getByRole('button', { name: 'Stop dictation', exact: true })
    let step = 'the microphone did not start'
    pieces = 0
    await stop
      .waitFor({ timeout: 10_000 })
      .then(async () => {
        step = 'dictation could not be stopped'
        await page.waitForTimeout(2500) // The test microphone is heard; a piece is recorded.
        await stop.click({ timeout: 5000 })
        step = 'its words did not arrive'
        await page.waitForFunction(
          (element) => element.value.includes('Synthetic dictation'),
          await input.elementHandle(),
          { timeout: 15_000 },
        )
        step = ''
      })
      .catch(() => {})
    if (step)
      fail(
        `${label}: dictation did not reach the composer: ${step} (${pieces} recorded pieces sent, composer holds ${JSON.stringify(await input.inputValue().catch(() => null))})`,
      )

    // Voice, GPT-Live's browser side, in the app page (the Coach's voice runs there) and in the
    // Resume Builder's frame (its own policy, and the microphone the app page delegates to it).
    await page.goto(`${origin}/resume-builder`, { waitUntil: 'load' })
    const editor = page.frameLocator('iframe[title="Resume Builder workspace"]')
    await editor.locator('body *').first().waitFor()
    const frame = page.frames().find((f) => f.url().includes('/resume-builder/'))
    for (const [where, target] of [
      ['the app page', page],
      ['the Resume Builder', frame],
    ]) {
      const live = await target.evaluate(liveVoice)
      if (live.error || !live.offer || typeof live.session !== 'number')
        fail(`${label}: GPT-Live in ${where}: ${JSON.stringify(live)}`)
    }

    // The Resume Builder's editor has no boxes while its library covers it (a quarter of the
    // module's start went on laying it out there, resume-builder/embedded.mjs), and once a resume
    // is opened it is laid out and the fit of its page measured: what the app says of the fit is
    // no longer what it said of a page it could not measure.
    const laidOut = () =>
      frame.evaluate(() => document.querySelector('main.workspace').getClientRects().length > 0)
    await frame.locator('#resume-library-dialog[open]').waitFor()
    if (await laidOut()) fail(`${label}: the Resume Builder's editor is laid out under its library`)
    const unmeasured = await frame.locator('#fit-state').textContent()
    await frame.locator('[data-library-open]').first().click()
    await frame
      .waitForFunction(
        (unmeasured) => document.getElementById('fit-state').textContent !== unmeasured,
        unmeasured,
        { timeout: 10000 },
      )
      .catch(() => fail(`${label}: an opened resume's page fit was not measured`))
    if (!(await laidOut())) fail(`${label}: the Resume Builder's editor stayed hidden once opened`)

    for (const violation of violations) fail(`${label}: policy violation ${violation}`)

    // Last, the policy is enforced: an injected script does not run, and the browser says so.
    expectViolation = true
    const ran = await page.evaluate(async () => {
      const script = document.createElement('script')
      script.textContent = 'window.__injected = true'
      document.body.append(script)
      await new Promise((resolve) => setTimeout(resolve, 300))
      return window.__injected === true
    })
    if (ran || expectViolation === true) fail(`${label}: an injected script was not blocked`)

    console.log(`${label}: ${PAGES.length} pages, ${violations.size} violations`)
    await context.close()
  }
} finally {
  await browser.close()
  rmSync(resolve(voice, '..'), { recursive: true })
}
if (failures.length) {
  console.error(`\n${failures.length} policy check${failures.length === 1 ? '' : 's'} failed`)
  process.exit(1)
}
console.log(
  'PASS: the page policy is enforced and breaks no page, embedded tool, font or voice step',
)
