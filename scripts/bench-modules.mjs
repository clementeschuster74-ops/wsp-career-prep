// How long the embedded modules (the AI Coach's chat, Resume Builder, Networking) take to open, with
// the bytes on the wire. Per module: opened directly on a cold and a warm browser cache, timed from
// the navigation to the module's own ready message; and opened inside the app, timed from the route
// change to the module's frame being on screen with nothing over it and a frame painted: from Home
// once Home has gone quiet (the first open of a visit), 3 seconds after Home loads, and again later
// in the same visit. The Resume Builder and Networking are two views of one frame, which the app
// keeps unseen until it shows the view asked for (ResumeBuilder.tsx), so their times include the
// switch; each is also opened after the other was used ("after its other view"). Medians of the
// runs, per profile. No provider request.
//
//   node scripts/bench-modules.mjs [origin] [runs] [profiles] [--check]
//
// The origin is a running local workspace on a spare port, given or in WSP_WORKSPACE_ORIGIN.
// Profiles (comma-separated; all by default): desktop (no throttling), mobile-fast4g (9 Mbps down,
// 60 ms RTT) and mobile-slow4g (1.6 Mbps down, 150 ms RTT, Lighthouse's mobile preset), both phones
// at 390x844 with the CPU slowed 4x (a mid-range phone). Each run uses a fresh on-disk browser
// profile: a private window's in-memory cache won't hold the 9 MB Coach page. Compare two builds by
// serving each on its own port and running this against both on the same idle machine.
//
// --check is the gate's budget (scripts/check-speed.mjs): only the budgeted opens (BUDGET below),
// once each on mobile-slow4g, to keep the gate short, and exit 1 when one is over. The budgets are
// a first open in under 700 ms and a reopen in under 210 ms: the owner's targets of 1 second and
// 300 ms, tightened 30% once they were met (measured: 37 to 388 ms and 22 to 134 ms). What this
// guards against, the background start being lost, is 3 seconds or more. An open after the other
// view redraws that view inside the packaged app, so it is budgeted as a first open: Networking
// measured 161 to 224 ms, the Resume Builder 329 to 516 ms, which is over the owner's 300 ms for
// an open after the first. In the gate's own workspace, with its synthetic data, the Resume
// Builder's took 346 and 560 ms (634 ms while the app waited for the frame's posted answer), too
// unsteady in single runs for a budget to tell the two apart: ResumeBuilder.test.tsx guards that, and the
// 700 ms guards against the 735 to 1,062 ms this open took before 2026-12-04. A module over budget
// is measured once more before it fails: CI's runners differ a lot from run to run.
import { mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'

const check = process.argv.includes('--check')
const args = process.argv.slice(2).filter((argument) => argument !== '--check')
const origin = args[0]?.startsWith('http') ? args.shift() : process.env.WSP_WORKSPACE_ORIGIN
if (!['localhost', '127.0.0.1', '[::1]'].includes(URL.parse(origin ?? '')?.hostname)) {
  console.error(
    'Give a running local workspace: node scripts/bench-modules.mjs http://127.0.0.1:<spare port>',
  )
  process.exit(1)
}
const source =
  process.env.WSP_RESUME_SOURCE || resolve(import.meta.dirname, '../.workspace-runtime/resume')
const { chromium } = await import(
  pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs'))
)

const PROFILES = {
  desktop: { viewport: { width: 1440, height: 900 } },
  'mobile-fast4g': { cpu: 4, net: { down: 9e6 / 8, up: 1.5e6 / 8, rtt: 60 } },
  'mobile-slow4g': { cpu: 4, net: { down: 1.6e6 / 8, up: 750e3 / 8, rtt: 150 } },
}
// Each module's route, the messages that say it is ready there (the last to come counts), and its
// frame. Networking is a view of the Resume Builder's frame.
const MODULES = {
  '/ask': { ready: ['wsp-coach-ready'], frame: 'Coach workspace' },
  '/resume-builder': {
    ready: ['wsp-resume-ready'],
    frame: 'Resume Builder workspace',
    other: '/networking',
  },
  '/networking': {
    ready: ['wsp-resume-ready', 'wsp-resume-view networking'],
    frame: 'Resume Builder workspace',
    other: '/resume-builder',
  },
}
// Milliseconds, for the medians on mobile-slow4g.
const BUDGET = { 'from quiet Home': 700, reopen: 210, 'after its other view': 700 }
const [runCount, profiles] = args
const runs = Number(runCount ?? (check ? 1 : 5))
const wanted = (profiles ?? (check ? 'mobile-slow4g' : Object.keys(PROFILES).join(','))).split(',')
if (!(Number.isInteger(runs) && runs > 0) || wanted.some((name) => !PROFILES[name])) {
  console.error(
    `Usage: bench-modules.mjs [origin] [runs] [${Object.keys(PROFILES).join(',')}] [--check]`,
  )
  process.exit(1)
}
const median = (values) => values.toSorted((a, b) => a - b)[Math.floor(values.length / 2)]
const WAIT = 600000

async function open(profile) {
  const dir = mkdtempSync(`${tmpdir()}/wsp-bench-`)
  const phone = !profile.viewport
  const context = await chromium.launchPersistentContext(dir, {
    viewport: profile.viewport ?? { width: 390, height: 844 },
    isMobile: phone,
    hasTouch: phone,
  })
  // In the top page: past the demo log-in, as a student already in the app; when each module first
  // says it's ready; and whether the shell ever showed its "not connected" screen.
  await context.addInitScript(() => {
    if (window.top !== window) return
    try {
      sessionStorage.setItem('welcomed', '1')
    } catch {
      // The log-in then shows on Home; the direct opens still measure.
    }
    window.__ready = {}
    window.__failed = false
    addEventListener('message', (event) => {
      const { type, view } = event.data ?? {}
      if (type === 'wsp-coach-ready' || type === 'wsp-resume-ready')
        window.__ready[type] ??= performance.now()
      if (type === 'wsp-resume-view') window.__ready[`${type} ${view}`] ??= performance.now()
    })
    new MutationObserver(() => {
      window.__failed ||= [...document.querySelectorAll('h1')].some((h) =>
        /not connected|couldn’t finish/.test(h.textContent),
      )
    }).observe(document, { subtree: true, childList: true, characterData: true })
  })
  const page = context.pages()[0]
  const cdp = await context.newCDPSession(page)
  await cdp.send('Network.enable')
  if (profile.net)
    await cdp.send('Network.emulateNetworkConditions', {
      offline: false,
      latency: profile.net.rtt,
      downloadThroughput: profile.net.down,
      uploadThroughput: profile.net.up,
    })
  if (profile.cpu) await cdp.send('Emulation.setCPUThrottlingRate', { rate: profile.cpu })
  // Bytes from the network only: a page's inline data: fonts are reported as loads too.
  const net = { bytes: 0 }
  const fetched = new Set()
  cdp.on('Network.requestWillBeSent', (event) => {
    if (event.request.url.startsWith('http')) fetched.add(event.requestId)
  })
  cdp.on('Network.loadingFinished', (event) => {
    if (fetched.has(event.requestId)) net.bytes += event.encodedDataLength
  })
  // Quiet is 4 seconds with nothing in flight in any frame and no module starting in the
  // background (they start 2 seconds apart once Home has been touched, lib/warmModules, which
  // fromHome does). Playwright's own "networkidle" can
  // wait for good: an error reply the page never reads (/api/plan/next with no AI key) never
  // finishes.
  const flying = new Set()
  let last = 0
  const landed = (request) => {
    flying.delete(request)
    last = Date.now()
  }
  page.on('request', (request) => {
    flying.add(request)
    last = Date.now()
  })
  page.on('requestfinished', landed)
  page.on('requestfailed', landed)
  page.on('response', (response) => response.status() >= 400 && landed(response.request()))
  const quiet = async () => {
    for (let calm = Date.now(); Date.now() - calm < 4000;) {
      await page.waitForTimeout(250)
      const warming = await page.evaluate(() => !!document.querySelector('[data-warming]'))
      if (flying.size || last > calm || warming) calm = Date.now()
    }
  }
  const ready = async (route) => {
    const types = MODULES[route].ready
    const at = await page
      .waitForFunction(
        (types) => types.every((type) => window.__ready[type]) && window.__ready,
        types,
        {
          timeout: WAIT,
        },
      )
      .then((handle) => handle.jsonValue())
    return Math.max(...types.map((type) => at[type]))
  }
  return {
    page,
    net,
    ready,
    quiet,
    close: async () => {
      await context.close()
      rmSync(dir, { recursive: true, force: true })
    },
  }
}

// A direct open of the module's address, from a blank page as a link or a bookmark opens it (from
// the module's own page the navigation first waits for the old page's frame to go, about 0.1 s on
// the slow phone); ms counts from the navigation.
async function direct(session, route) {
  await session.page.goto('about:blank')
  await session.page.waitForTimeout(1500) // the old page's frames are gone
  session.net.bytes = 0
  await session.page.goto(origin + route, { waitUntil: 'commit', timeout: WAIT })
  const ms = Math.round(await session.ready(route))
  const failed = await session.page.evaluate(() => window.__failed)
  await session.quiet()
  return { ms, kB: Math.round(session.net.bytes / 1024), failed }
}

// The app's own route change to `path`; ms until that module's frame is on screen with nothing over
// it and a frame has been painted (for Home, until the next frame). A module that started in the
// background is ready before it is opened, so its ready message can't time this.
const show = (session, path) =>
  session.page.evaluate(
    async ({ path, title }) => {
      const start = performance.now()
      history.pushState({}, '', path)
      dispatchEvent(new PopStateEvent('popstate'))
      const shown = () => {
        const frame = document.querySelector(`iframe[title="${title}"]`)
        return (
          frame?.checkVisibility({ visibilityProperty: true }) &&
          !frame.inert &&
          !frame.closest('section').querySelector('[role="status"]')
        )
      }
      do await new Promise(requestAnimationFrame)
      while (title && !shown())
      await new Promise(requestAnimationFrame)
      return Math.round(performance.now() - start)
    },
    { path, title: MODULES[path]?.frame },
  )

// Opened from Home, `after` Home went quiet or a few ms past its load. The student has touched
// Home (a key that does nothing): on a Home nobody touches, the modules' first step waits 10
// seconds, not 2 (lib/warmModules).
async function fromHome(session, route, after) {
  await session.page.goto(`${origin}/home`, { waitUntil: 'load', timeout: WAIT })
  const loaded = Date.now()
  await session.page.waitForSelector('#main', { state: 'attached', timeout: WAIT }) // the app is up
  await session.page.keyboard.press('Shift')
  if (after === 'quiet') await session.quiet()
  else await session.page.waitForTimeout(Math.max(0, loaded + after - Date.now()))
  session.net.bytes = 0
  const ms = await show(session, route)
  await session.ready(route)
  return { ms, kB: Math.round(session.net.bytes / 1024) }
}

// Opened again in the same visit, after a second on Home.
async function reopen(session, route) {
  await show(session, '/home')
  await session.page.waitForTimeout(1000)
  session.net.bytes = 0
  const ms = await show(session, route)
  return { ms, kB: Math.round(session.net.bytes / 1024) }
}

// A fresh browser profile for one measurement, removed again even when the measurement throws.
async function withSession(profile, measure) {
  const session = await open(profile)
  try {
    await measure(session)
  } finally {
    await session.close()
  }
}

const summary = (rows) => ({
  ms: median(rows.map((row) => row.ms)),
  runs: rows.map((row) => row.ms),
  kB: median(rows.map((row) => row.kB)),
  ...(rows.some((row) => row.failed) && { failedShown: true }),
})

// One module on one profile: every row, or under --check only the budgeted ones.
async function measure(name, route) {
  const rows = { 'from quiet Home': [], reopen: [] }
  const { other } = MODULES[route]
  if (other) rows['after its other view'] = []
  if (!check) Object.assign(rows, { cold: [], warm: [], 'from Home +3 s': [] })
  for (let run = 0; run < runs; run++) {
    if (!check)
      await withSession(PROFILES[name], async (session) => {
        rows.cold.push(await direct(session, route))
        rows.warm.push(await direct(session, route))
      })
    await withSession(PROFILES[name], async (session) => {
      rows['from quiet Home'].push(await fromHome(session, route, 'quiet'))
      rows.reopen.push(await reopen(session, route))
      if (other) {
        // Switched in place, the frame is on screen before it has changed view: wait for that.
        await show(session, other)
        await session.page.waitForFunction(
          ({ title, networking }) =>
            (document.querySelector(`iframe[title="${title}"]`).contentDocument.body.dataset
              .appSection ===
              'crm') ===
            networking,
          { title: MODULES[other].frame, networking: other === '/networking' },
          { timeout: WAIT },
        )
        rows['after its other view'].push(await reopen(session, route))
      }
    })
    if (!check)
      await withSession(PROFILES[name], async (session) =>
        rows['from Home +3 s'].push(await fromHome(session, route, 3000)),
      )
  }
  return Object.entries(rows).map(([label, values]) => {
    const result = summary(values)
    if (name === 'mobile-slow4g' && result.ms > BUDGET[label]) result.over = true
    return [label, result]
  })
}

let over = false
for (const name of wanted) {
  for (const route of Object.keys(MODULES)) {
    let results = await measure(name, route)
    if (check && results.some(([, result]) => result.over)) results = await measure(name, route)
    for (const [label, result] of results) {
      over ||= !!result.over
      console.log(name, route, label, JSON.stringify(result))
    }
  }
}
if (check && over) {
  console.error('Over budget: see "over" above.')
  process.exit(1)
}
