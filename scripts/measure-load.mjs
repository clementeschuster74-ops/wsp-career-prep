// How fast the app opens and responds, measured in headless Chromium against a running workspace's
// production build.
//   node scripts/measure-load.mjs [origin] [--runs 5] [--profiles 4g,desktop,3g] [--only load|interact] [--out file.json]
//   node scripts/measure-load.mjs [origin] --check     the budgets below, on the slow 4G phone
// The origin defaults to WSP_WORKSPACE_ORIGIN. To compare two builds, run it against each on the
// same machine with nothing else running, in alternation, and compare the medians it prints.
//
// Load: a cold cache each run (a new browser context), timed to the frame after the screen's own
// content is drawn, and to when the page can answer a tap (no long task still running). A repeat
// visit reloads with everything cached (the second visit: from the service worker's copy, where
// the build has one), and once more with the network off. Interact: the app loaded and idle, then
// real taps and keys, each timed as the browser times it (input to next paint) and to the frame
// that shows the result, with the network unlimited so only the device is timed; scrolling and
// the menu's animation are counted in frames. Medians over the runs. The network and CPU limits
// are Chromium's own emulation, not a real phone. A returning student is the app's own demo
// progress (the sidebar's Demo progress menu), loaded once at the start.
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
const check = args.includes('--check')
const RUNS = Number(flag('runs', 5))
const only = check ? '' : flag('only', '')
let seed

// What `--check` holds a build to on the slow 4G phone (medians of the runs): [budget, target].
// The target is the product's requirement. The budget is what the slowest of GitHub's runners
// does plus about 10 to 20% (the same build takes up to two thirds longer on one runner than on
// another), so a change that makes the app clearly slower fails and a slow runner does not. It
// only ever goes down, in the change that makes the app faster and by as much as that change
// measured, until it is the target. The bytes are the same on every machine and are held exactly.
// Times in ms, sizes in kB as sent (Brotli where the gateway has a copy, else gzip).
const BUDGETS = {
  'log-in, new student': { usable: [1600, 2000], lcp: [1650, 1800] },
  'Home, first visit': {
    usable: [2850, 2000],
    lcp: [2850, 1800],
    cls: [0.05, 0.05],
    jsKB: [220, 150],
  },
  'Home, repeat visit': { usable: [1100, 500] },
  // With no network at all: the service worker's copy (public/sw.js). No reading is over.
  'Home, offline': { usable: [1100, 500] },
}
// The same for taps and keys, as the browser times them (input to next paint): the median, or
// for a word typed fast its slowest key. Before a key showed ahead of its list, a key read 128 ms
// here and 300 ms typed fast; budgets with room for a runner twice as slow as where they read
// 32 and 64 ms, to come down to what GitHub's runners read.
// Opening the phone's menu read 96 to 104 ms while the tap also set the page behind it aside
// (restyling all of it), and 56 to 64 ms once that waits for the menu to have opened. Closing it
// over the question list read 168 to 250 ms while the tap brought the page back, and 80 to 104 ms
// once that waits for the close to have started.
const TAP_BUDGETS = {
  'open the menu': [120, 100],
  'close the menu': [130, 100],
  'search all questions, per key': [80, 50],
  'search all questions, typed fast': [160, 100],
}

const kbps = (n) => (n * 1000) / 8
const PROFILES = {
  // A mid-range phone on slow 4G (Lighthouse's mobile preset): 1.6 Mbps down, 750 kbps up,
  // 150 ms round trip, CPU 4x slower. The profile the product's targets are set on.
  '4g': {
    context: devices['iPhone 13'],
    cpu: 4,
    net: { down: kbps(1600), up: kbps(750), rtt: 150 },
  },
  // A laptop on broadband: no limits.
  desktop: { context: { viewport: { width: 1440, height: 900 } }, cpu: 1 },
  // A slow phone on slow 3G: 400 kbps both ways, 400 ms round trip, CPU 6x slower.
  '3g': {
    context: devices['iPhone 13'],
    cpu: 6,
    net: { down: kbps(400), up: kbps(400), rtt: 400 },
  },
}
const profiles = check ? ['4g'] : flag('profiles', '4g').split(',')

// What the page records about itself.
const observe = () => {
  const m = (window.__m = { long: [], events: [], lcp: 0, fcp: 0, cls: 0, frames: null })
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
  // Every frame's length while `frames` is an array (scrolling, an animation).
  let last = 0
  const tick = (t) => {
    if (m.frames) m.frames.push(t - last)
    last = t
    requestAnimationFrame(tick)
  }
  requestAnimationFrame(tick)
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
  const throttle = async (net = profile.net, offline = false) => {
    await cdp.send('Emulation.setCPUThrottlingRate', { rate: profile.cpu })
    await cdp.send('Network.emulateNetworkConditions', {
      offline,
      latency: net?.rtt ?? 0,
      downloadThroughput: net?.down ?? -1,
      uploadThroughput: net?.up ?? -1,
    })
  }
  return { context, page, cdp, throttle }
}

// The frame after the one that drew `text`, in page time: it is on screen, not only in the page.
const shown = async (page, text, timeout = 240_000) => {
  const key = `__shown ${text.selector} ${text.text}`
  await page.evaluate((k) => delete window[k], key).catch(() => {})
  return page
    .waitForFunction(
      ({ t, key }) => {
        const el = [...document.querySelectorAll(t.selector)].find(
          (e) => (!t.text || e.textContent.includes(t.text)) && e.getClientRects().length,
        )
        if (!el) return false
        if (window[key]) return performance.now()
        window[key] = true
        return false
      },
      { t: text, key },
      { polling: 'raf', timeout },
    )
    .then((h) => h.jsonValue())
}

const HOME = { selector: 'main *', text: 'Your next step' }
const LOADS = {
  // A new student's first visit: the log-in.
  'log-in, new student': {
    path: '/home',
    seeded: false,
    welcomed: false,
    ready: { selector: 'input[type=password]' },
  },
  // A student with history opening Home with nothing cached, then again with everything cached.
  'Home, first visit': { path: '/home', seeded: true, welcomed: true, ready: HOME },
  'Home, repeat visit': { path: '/home', seeded: true, welcomed: true, warm: true, ready: HOME },
  // And again with the network gone.
  'Home, offline': {
    path: '/home',
    seeded: true,
    welcomed: true,
    warm: true,
    offline: true,
    ready: HOME,
  },
  // A shared link straight to the question list.
  'Questions, by link': {
    path: '/questions',
    seeded: true,
    welcomed: true,
    ready: { selector: 'main button', text: 'ACC-1' },
  },
}

async function load(browser, profile, spec) {
  const s = await open(browser, profile, spec)
  if (spec.warm) {
    await s.page.goto(origin + spec.path, { waitUntil: 'load' })
    await shown(s.page, spec.ready)
    await s.page.waitForTimeout(4000) // The idle prefetch of the other pages fills the cache.
    // And the service worker, where the build has one, keeps the page and those files: the
    // visit measured next opens from its copy.
    const worker = () =>
      fetch('/sw.js').then((r) => r.ok && /javascript/.test(r.headers.get('Content-Type')))
    // (Asked in a loop: Playwright's waitForFunction takes a promise for a yes.)
    const kept = () => caches.match('/').then(Boolean)
    if (await s.page.evaluate(worker))
      for (let tries = 300; !(await s.page.evaluate(kept)); tries--) {
        if (!tries) throw new Error('The service worker kept nothing within 30 s.')
        await s.page.waitForTimeout(100)
      }
  }
  // Offline is the page's network gone (after these conditions are set, Playwright's own
  // setOffline does nothing).
  await s.throttle(undefined, spec.offline)
  let ready
  try {
    await (spec.warm
      ? s.page.reload({ waitUntil: 'commit' })
      : s.page.goto(origin + spec.path, { waitUntil: 'commit' }))
    ready = await shown(s.page, spec.ready, spec.offline ? 30_000 : undefined)
  } catch (error) {
    if (!spec.offline) throw error
    await s.context.close()
    return { usable: null } // Nothing opened without a network.
  }
  await s.page.waitForTimeout(2500)
  const result = await s.page.evaluate((ready) => {
    const m = window.__m
    // Usable: the content is shown and no long task is still running.
    let usable = ready
    for (const [start, d] of m.long.sort((a, b) => a[0] - b[0]))
      if (start <= usable + 50 && start + d > usable) usable = start + d
    const all = performance.getEntriesByType('resource')
    const js = all.filter((e) => /\.js(\?|$)/.test(e.name))
    const kB = (xs) =>
      Math.round(
        xs.filter((e) => e.responseEnd <= usable).reduce((n, e) => n + e.encodedBodySize, 0) / 100,
      ) / 10
    return {
      shown: Math.round(ready),
      usable: Math.round(usable),
      fcp: Math.round(m.fcp),
      lcp: Math.round(m.lcp),
      cls: Math.round(m.cls * 1000) / 1000,
      // Main-thread blocking up to 2.5 s after the screen is shown.
      tbt: Math.round(m.long.reduce((n, [, d]) => n + Math.max(0, d - 50), 0)),
      // What arrived before the page was usable, as sent (Brotli or gzip).
      jsKB: kB(js),
      jsFiles: js.filter((e) => e.responseEnd <= usable).length,
      allKB: kB(all),
    }
  }, ready)
  await s.context.close()
  return result
}

// One tap: do it, wait for its result, and report the slowest input event's own duration (input
// to next paint, as INP counts it, in 8 ms steps) and the wall time to the frame with the result.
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
// Each key on its own: the slowest event of that key.
async function keys(page, name, input, text, out) {
  for (const key of text) {
    await page.evaluate(() => (window.__m.events.length = 0))
    await input.press(key)
    await page.waitForTimeout(350)
    const events = await page.evaluate(() => window.__m.events)
    ;(out[name] ??= { ms: [], inp: [] }).inp.push(Math.max(0, ...events.map((e) => e[2])))
  }
}
// A word typed at a quick pace, so a key lands while the list still draws the one before it: the
// slowest event of the word.
async function typed(page, name, input, text, out) {
  await page.evaluate(() => (window.__m.events.length = 0))
  await input.pressSequentially(text, { delay: 120 })
  await page.waitForTimeout(350)
  const events = await page.evaluate(() => window.__m.events)
  ;(out[name] ??= { ms: [], inp: [] }).inp.push(Math.max(0, ...events.map((e) => e[2])))
}
// Frames per second while `doIt` runs, the share of frames over 25 ms and the longest one.
async function frames(page, name, doIt, out) {
  await page.evaluate(() => (window.__m.frames = []))
  await doIt()
  const f = (
    await page.evaluate(() => {
      const f = window.__m.frames
      window.__m.frames = null
      return f
    })
  ).slice(1)
  const total = f.reduce((a, b) => a + b, 0)
  ;(out[name] ??= { fps: [], slow: [], worst: [] }).fps.push(
    Math.round((f.length / total) * 10000) / 10,
  )
  out[name].slow.push(Math.round((f.filter((x) => x > 25).length / f.length) * 1000) / 10)
  out[name].worst.push(Math.round(Math.max(...f)))
}

async function interact(browser, profile, out, fps) {
  const s = await open(browser, profile, { seeded: true, welcomed: true })
  const { page } = s
  const mobile = profile.context.isMobile
  await page.goto(origin + '/home', { waitUntil: 'load' })
  await shown(page, HOME)
  await page.waitForTimeout(5000) // The background prefetch of the other pages.
  // Responsiveness is the device's: the network stays unlimited.
  await s.throttle(null)
  const scroll = (yDistance) =>
    s.cdp.send('Input.synthesizeScrollGesture', { x: 190, y: 420, yDistance, speed: 1600 })
  const scrolled = (name) =>
    frames(
      page,
      name,
      async () => {
        await scroll(-2400)
        await scroll(2400)
      },
      fps,
    )
  await scrolled('scroll Home')
  // A sidebar page: on a phone the menu opens first (timed as its own step, its animation
  // counted in frames), and the button is found before the clock starts, so the harness's own
  // lookup isn't counted.
  const nav = async (label, ready) => {
    if (mobile)
      await frames(
        page,
        'open the menu',
        () =>
          act(
            page,
            'open the menu',
            () => page.click('button[aria-label="Menu"]'),
            { selector: 'button[aria-label="Close navigation"]' },
            out,
          ),
        fps,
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
  await scrolled('scroll all questions')
  const search = page.locator('input[aria-label="Search all questions"]')
  await search.click()
  await keys(page, 'search all questions, per key', search, 'ebitda', out)
  await shown(page, { selector: 'main mark, main button', text: 'EBITDA' }, 20_000)
  await act(
    page,
    'clear the search',
    () => search.fill(''),
    { selector: 'main button', text: 'ACC-1' },
    out,
  )
  await typed(page, 'search all questions, typed fast', search, 'ebitda', out)
  // The next step starts from a list that has finished drawing, as every step does.
  await search.fill('')
  await shown(page, { selector: 'main button', text: 'ACC-1' })
  await page.waitForTimeout(400)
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
  // Closed again over the longest page, with nothing picked: the page comes back whole.
  if (mobile) {
    await page.click('button[aria-label="Menu"]')
    await page.waitForTimeout(600)
    await act(
      page,
      'close the menu',
      () => page.click('button[aria-label="Close navigation"]'),
      { selector: 'button[aria-label="Menu"]' },
      out,
    )
  }
  await nav('Applications', { selector: 'main h1', text: 'Applications' })
  await nav('Home', HOME)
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
  await page.goto(origin + '/home', { waitUntil: 'load' })
  await page.click('[aria-label="Demo progress"]')
  await page.click('text=Load demo progress')
  await page.waitForFunction(() => Object.values(localStorage).some((v) => v.includes('"drills"')))
  await page.waitForTimeout(1000)
  seed = await page.evaluate(() => Object.fromEntries(Object.entries(localStorage)))
  await page.close()
}
const report = { origin, runs: RUNS, at: new Date().toISOString(), load: {}, interact: {}, fps: {} }
const measure = async (name, profile, spec) => {
  const runs = []
  for (let i = 0; i < (name === '3g' ? Math.min(RUNS, 3) : RUNS); i++)
    runs.push(await load(browser, profile, spec))
  return Object.fromEntries(Object.keys(runs[0]).map((k) => [k, median(runs.map((r) => r[k]))]))
}
const say = (name, label, row) => console.log(name.padEnd(8), label.padEnd(36), JSON.stringify(row))
for (const name of profiles) {
  const profile = PROFILES[name]
  if (only !== 'interact') {
    for (const [label, spec] of Object.entries(LOADS)) {
      if (check && !BUDGETS[label]) continue
      let row = await measure(name, profile, spec)
      // A shared CI machine has slow minutes. A row over its budget is measured once more and
      // keeps the better figure of the two: a build that is slower is over both times.
      if (check && Object.entries(BUDGETS[label]).some(([k, [budget]]) => row[k] > budget)) {
        say(name, `${label} (over, measuring again)`, row)
        const again = await measure(name, profile, spec)
        row = Object.fromEntries(Object.keys(row).map((k) => [k, Math.min(row[k], again[k])]))
      }
      report.load[`${name} | ${label}`] = row
      say(name, label, row)
    }
  }
  if (only !== 'load' && name !== '3g') {
    let out = {}
    const fps = {}
    for (let i = 0; i < RUNS; i++) await interact(browser, profile, out, fps)
    // As for a load: taps over their budget are measured once more, and the better figure kept.
    const over = () =>
      Object.entries(TAP_BUDGETS).filter(([label, [budget]]) => median(out[label].inp) > budget)
    if (check && over().length) {
      console.log(name.padEnd(8), `${over().map(([label]) => label)} (over, measuring again)`)
      const first = out
      out = {}
      for (let i = 0; i < RUNS; i++) await interact(browser, profile, out, {})
      for (const label of Object.keys(TAP_BUDGETS))
        if (median(first[label].inp) < median(out[label].inp)) out[label] = first[label]
    }
    for (const [label, v] of Object.entries(out)) {
      const row = { inp: median(v.inp), worstInp: Math.max(...v.inp), ms: median(v.ms) }
      report.interact[`${name} | ${label}`] = row
      say(name, label, row)
    }
    for (const [label, v] of Object.entries(fps)) {
      const row = {
        fps: median(v.fps),
        slowFramesPct: median(v.slow),
        worstFrameMs: Math.max(...v.worst),
      }
      report.fps[`${name} | ${label}`] = row
      say(name, label, row)
    }
  }
}
await browser.close()
if (flag('out')) writeFileSync(flag('out'), JSON.stringify(report, null, 1))

if (check) {
  let over = 0
  console.log('\nBudgets, slow 4G phone, median of', RUNS)
  for (const [label, [budget, target]] of Object.entries(TAP_BUDGETS)) {
    const value = report.interact[`4g | ${label}`].inp
    if (value > budget) over++
    console.log(
      `${value > budget ? 'OVER' : 'ok  '} ${label.padEnd(34)}`,
      `${String(value).padStart(5)}  budget ${String(budget).padStart(5)}  target ${String(target).padStart(5)}`,
      value <= target ? ' (meets the target)' : '',
    )
  }
  for (const [label, budgets] of Object.entries(BUDGETS))
    for (const [metric, [budget, target]] of Object.entries(budgets)) {
      const value = report.load[`4g | ${label}`][metric]
      const fails = value == null || value > budget
      if (fails) over++
      console.log(
        `${fails ? 'OVER' : 'ok  '} ${label.padEnd(22)} ${metric.padEnd(7)}`,
        `${String(value).padStart(7)}  budget ${String(budget).padStart(5)}  target ${String(target).padStart(5)}`,
        value != null && value <= target ? ' (meets the target)' : '',
      )
    }
  if (over) {
    console.error(
      `\n${over} over budget: the app loads or answers slower, or sends more, than it did.`,
    )
    process.exit(1)
  }
}
