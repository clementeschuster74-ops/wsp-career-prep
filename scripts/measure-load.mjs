// How fast the app opens and responds, measured in headless Chromium against a running workspace.
//   node scripts/measure-load.mjs [origin] [--runs 5] [--profiles desktop,4g,3g] [--only load|interact] [--out file.json]
// The origin defaults to WSP_WORKSPACE_ORIGIN. To compare two builds, run it against each on the
// same machine with nothing else running, and compare the medians it prints.
//
// Load: a cold cache each run (a new browser context), timed to the first frame that shows the
// screen's own content. Interact: the app loaded and idle, then real clicks and keys, timed to the
// next frame that shows the result, with the network unlimited so only the device is timed.
// Medians over the runs. The network and CPU limits are Chromium's own emulation. A returning
// student is the app's own demo progress (the sidebar's Demo progress menu), loaded once at the start.
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
import { writeFileSync } from 'node:fs'
const { chromium, devices } = await import(
  pathToFileURL(
    resolve(
      process.env.WSP_RESUME_SOURCE || resolve(import.meta.dirname, '../.workspace-runtime/resume'),
      'node_modules/playwright/index.mjs',
    ),
  )
)
const args = process.argv.slice(2)
const origin = args[0]?.startsWith('http') ? args[0] : process.env.WSP_WORKSPACE_ORIGIN
if (!origin) {
  console.error('Give a running workspace: node scripts/measure-load.mjs http://127.0.0.1:<port>')
  process.exit(1)
}
const flag = (name, fallback) => {
  const i = args.indexOf(`--${name}`)
  return i < 0 ? fallback : args[i + 1]
}
const RUNS = Number(flag('runs', 5))
const only = flag('only', '')
let seed

const kbps = (n) => (n * 1000) / 8
const PROFILES = {
  // A laptop on broadband: no limits.
  desktop: { context: { viewport: { width: 1440, height: 900 } }, cpu: 1 },
  // A mid phone on slow 4G (Lighthouse's mobile preset): 1.6 Mbps down, 750 kbps up, 150 ms RTT, CPU 4x slower.
  '4g': {
    context: devices['iPhone 13'],
    cpu: 4,
    net: { down: kbps(1600), up: kbps(750), rtt: 150 },
  },
  // A slow phone on slow 3G: 400 kbps both ways, 400 ms RTT, CPU 6x slower.
  '3g': {
    context: devices['iPhone 13'],
    cpu: 6,
    net: { down: kbps(400), up: kbps(400), rtt: 400 },
  },
}
const profiles = flag('profiles', 'desktop,4g,3g').split(',')

// What the page records about itself.
const observe = () => {
  const m = (window.__m = { long: [], events: [], lcp: 0, fcp: 0, cls: 0 })
  const on = (type, fn, extra) => {
    try {
      new PerformanceObserver((l) => l.getEntries().forEach(fn)).observe({
        type,
        buffered: true,
        ...extra,
      })
    } catch {}
  }
  on('paint', (e) => e.name === 'first-contentful-paint' && (m.fcp = e.startTime))
  on('largest-contentful-paint', (e) => (m.lcp = e.startTime))
  on('longtask', (e) => m.long.push([e.startTime, e.duration]))
  on('layout-shift', (e) => !e.hadRecentInput && (m.cls += e.value))
  on('event', (e) => m.events.push([e.name, e.startTime, e.duration]), { durationThreshold: 16 })
}

const median = (xs) => {
  const s = xs.filter((x) => x != null && !Number.isNaN(x)).sort((a, b) => a - b)
  return s.length ? s[Math.floor((s.length - 1) / 2)] : null
}

async function open(browser, profile, { seeded, welcomed }) {
  const context = await browser.newContext(profile.context)
  await context.addInitScript(
    ({ seed, seeded, welcomed }) => {
      if (seeded && !localStorage.length)
        for (const [k, v] of Object.entries(seed)) localStorage.setItem(k, v)
      if (welcomed) sessionStorage.setItem('welcomed', '1')
    },
    { seed, seeded, welcomed },
  )
  await context.addInitScript(observe)
  const page = await context.newPage()
  const cdp = await context.newCDPSession(page)
  await cdp.send('Network.enable')
  await cdp.send('Performance.enable')
  let bytes = 0
  let requests = 0
  cdp.on('Network.loadingFinished', (e) => {
    bytes += e.encodedDataLength
    requests++
  })
  const throttle = async (net = profile.net) => {
    await cdp.send('Emulation.setCPUThrottlingRate', { rate: profile.cpu })
    await cdp.send('Network.emulateNetworkConditions', {
      offline: false,
      latency: net?.rtt ?? 0,
      downloadThroughput: net?.down ?? -1,
      uploadThroughput: net?.up ?? -1,
    })
  }
  const cpuMs = async () => {
    const { metrics } = await cdp.send('Performance.getMetrics')
    const get = (n) => Math.round(metrics.find((x) => x.name === n).value * 1000)
    return {
      script: get('ScriptDuration'),
      task: get('TaskDuration'),
      layout: get('LayoutDuration') + get('RecalcStyleDuration'),
    }
  }
  return { context, page, throttle, cpuMs, transferred: () => ({ bytes, requests }) }
}

// The first frame in which `text` is on screen, in page time.
const shown = (page, text, timeout = 240_000) =>
  page
    .waitForFunction(
      (t) => {
        const el = [...document.querySelectorAll(t.selector)].find(
          (e) => (!t.text || e.textContent.includes(t.text)) && e.getClientRects().length,
        )
        return el ? performance.now() : false
      },
      text,
      { polling: 'raf', timeout },
    )
    .then((h) => h.jsonValue())

const LOADS = {
  // A new student's first visit: the log-in.
  'home, first visit': {
    path: '/home',
    seeded: false,
    welcomed: false,
    ready: { selector: 'input[type=password]' },
  },
  // A student with history reloading Home.
  'home, returning': {
    path: '/home',
    seeded: true,
    welcomed: true,
    ready: { selector: 'main *', text: 'Your next step' },
  },
  // A shared link straight to the question list.
  questions: {
    path: '/questions',
    seeded: true,
    welcomed: true,
    ready: { selector: 'main button', text: 'ACC-1' },
  },
}

async function load(browser, profile, spec, warm) {
  const s = await open(browser, profile, spec)
  if (warm) {
    // A repeat visit: everything already in the HTTP cache.
    await s.page.goto(origin + spec.path, { waitUntil: 'networkidle' })
    await s.page.waitForTimeout(500)
  }
  await s.throttle()
  const before = s.transferred()
  const cpu0 = await s.cpuMs()
  await (warm
    ? s.page.reload({ waitUntil: 'commit' })
    : s.page.goto(origin + spec.path, { waitUntil: 'commit' }))
  const ready = await shown(s.page, spec.ready)
  const atReady = s.transferred()
  const cpu1 = await s.cpuMs()
  await s.page.waitForTimeout(1500)
  const m = await s.page.evaluate(() => window.__m)
  const result = {
    ready: Math.round(ready),
    fcp: Math.round(m.fcp),
    lcp: Math.round(m.lcp),
    // Main-thread blocking up to 1.5 s after the screen is ready.
    tbt: Math.round(m.long.reduce((n, [, d]) => n + Math.max(0, d - 50), 0)),
    cls: Math.round(m.cls * 1000) / 1000,
    script: cpu1.script - (warm ? 0 : cpu0.script),
    kB: Math.round((atReady.bytes - before.bytes) / 1000),
    requests: atReady.requests - before.requests,
  }
  await s.context.close()
  return result
}

// One interaction: do it, wait for its result, and report the wall time to that frame and the
// slowest input event's own duration (input to next paint, as INP counts it).
async function act(page, name, doIt, ready, out) {
  await page.evaluate(() => (window.__m.events.length = 0))
  const start = await page.evaluate(() => performance.now())
  await doIt()
  const end = await shown(page, ready, 60_000)
  await page.waitForTimeout(400)
  const events = await page.evaluate(() => window.__m.events)
  ;(out[name] ??= { ms: [], inp: [] }).ms.push(Math.round(end - start))
  out[name].inp.push(Math.max(0, ...events.map((e) => e[2])))
}

async function interact(browser, profile, out) {
  const s = await open(browser, profile, { seeded: true, welcomed: true })
  const { page } = s
  const mobile = profile.context.isMobile
  await page.goto(origin + '/home', { waitUntil: 'networkidle' })
  await page.waitForTimeout(1500) // The background prefetch of the other pages.
  // Responsiveness is the CPU's: the network stays unlimited so only the device is timed.
  await s.throttle(null)
  // A sidebar page: on a phone the menu opens first (timed as its own step), and the button is
  // found before the clock starts, so the harness's own lookup isn't counted.
  const nav = async (label, ready) => {
    if (mobile)
      await act(
        page,
        'open the menu',
        () => page.click('button[aria-label="Menu"]'),
        { selector: 'button[aria-label="Close navigation"]' },
        out,
      )
    const button = await page
      .getByRole('button', { name: label, exact: true })
      .first()
      .elementHandle()
    await act(page, `open ${label}`, () => button.click(), ready, out)
  }
  // Topics are tabs on a wide screen and a native select on a phone.
  const topic = async (name) => {
    const select = page.locator('main .mobile-topic-picker select')
    if (mobile)
      await select.selectOption({
        index: await select
          .locator('option')
          .evaluateAll((os, n) => os.findIndex((o) => o.textContent.startsWith(n)), name),
      })
    else
      await page
        .locator('main [role=tab]')
        .filter({ hasText: new RegExp(`^${name}\\s*\\d+$`) })
        .click()
  }
  await nav('Questions', { selector: 'main button', text: 'ACC-1' })
  await act(
    page,
    'switch topic to Valuation',
    () => topic('Valuation'),
    { selector: 'main button', text: 'VAL-1' },
    out,
  )
  await act(
    page,
    'switch topic to All',
    () => topic('All'),
    { selector: 'main h2, main h3', text: 'Accounting' },
    out,
  )
  const search = page.locator('input[aria-label="Search all questions"]')
  await act(
    page,
    'type "ebitda" in question search',
    () => search.pressSequentially('ebitda', { delay: 120 }),
    { selector: 'main mark, main button', text: 'EBITDA' },
    out,
  )
  await act(
    page,
    'clear the search',
    () => search.fill(''),
    { selector: 'main button', text: 'ACC-1' },
    out,
  )
  await act(
    page,
    'open a question',
    () => page.click('button[aria-label="Open question ACC-1"]'),
    { selector: 'main *', text: 'Other wordings' },
    out,
  )
  await act(
    page,
    'back to the list',
    () => page.goBack(),
    { selector: 'main button', text: 'ACC-2' },
    out,
  )
  await act(
    page,
    'star a question',
    () => page.click('button[aria-label="Star question"]'),
    {
      selector:
        'button[aria-label="Unstar question"], button[aria-pressed="true"][aria-label*="tar"]',
    },
    out,
  )
  await nav('Applications', { selector: 'main h1', text: 'Applications' })
  await nav('Home', { selector: 'main *', text: 'Your next step' })
  if (!mobile) {
    await act(
      page,
      'open search (Ctrl K) and type "valuation"',
      async () => {
        await page.keyboard.press('Control+k')
        await page.keyboard.type('valuation', { delay: 120 })
      },
      { selector: '[role=option]', text: 'aluation' },
      out,
    )
  }
  await s.context.close()
}

const browser = await chromium.launch()
{
  const page = await browser.newPage({ viewport: { width: 1440, height: 900 } })
  await page.addInitScript(() => sessionStorage.setItem('welcomed', '1'))
  await page.goto(origin + '/home', { waitUntil: 'networkidle' })
  await page.click('[aria-label="Demo progress"]')
  await page.click('text=Load demo progress')
  await page.waitForFunction(() => Object.values(localStorage).some((v) => v.includes('"drills"')))
  await page.waitForTimeout(1000)
  seed = await page.evaluate(() => Object.fromEntries(Object.entries(localStorage)))
  await page.close()
}
const report = { origin, runs: RUNS, at: new Date().toISOString(), load: {}, interact: {} }
for (const name of profiles) {
  const profile = PROFILES[name]
  if (only !== 'interact') {
    for (const [label, spec] of Object.entries(LOADS)) {
      for (const warm of [false, true]) {
        if (warm && label !== 'home, returning') continue
        const runs = []
        for (let i = 0; i < (name === '3g' ? Math.min(RUNS, 3) : RUNS); i++)
          runs.push(await load(browser, profile, spec, warm))
        const row = Object.fromEntries(
          Object.keys(runs[0]).map((k) => [k, median(runs.map((r) => r[k]))]),
        )
        report.load[`${name} | ${label}${warm ? ' (repeat visit)' : ''}`] = row
        console.log(
          name.padEnd(8),
          (label + (warm ? ' (repeat)' : '')).padEnd(28),
          JSON.stringify(row),
        )
      }
    }
  }
  if (only !== 'load' && name !== '3g') {
    const out = {}
    for (let i = 0; i < RUNS; i++) await interact(browser, profile, out)
    for (const [label, v] of Object.entries(out)) {
      const row = { ms: median(v.ms), inp: median(v.inp), worst: Math.max(...v.ms) }
      report.interact[`${name} | ${label}`] = row
      console.log(name.padEnd(8), label.padEnd(40), JSON.stringify(row))
    }
  }
}
await browser.close()
if (flag('out')) writeFileSync(flag('out'), JSON.stringify(report, null, 1))
