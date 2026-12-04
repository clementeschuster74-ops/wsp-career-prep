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

const source =
  process.env.WSP_RESUME_SOURCE || resolve(import.meta.dirname, '../.workspace-runtime/resume')
const { chromium } = await import(
  pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs'))
)
await mkdir('output/playwright', { recursive: true })
const browser = await chromium.launch({ headless: true })
try {
  for (const width of [1440, 390]) {
    const context = await browser.newContext({ viewport: { width, height: 900 } })
    let release
    const gate = new Promise((resolve) => {
      release = resolve
    })
    let requests = 0
    await context.route('**/*', async (route) => {
      const url = new URL(route.request().url())
      if (
        /^\/(api|coach-api)\//.test(url.pathname) ||
        ['api.deepseek.com', 'generativelanguage.googleapis.com'].includes(url.hostname)
      ) {
        return route.fulfill({ status: 503, json: {} })
      }
      if (url.origin === origin && url.pathname === '/coach/') {
        requests++
        await gate
      }
      return route.continue()
    })
    await context.addInitScript(() => {
      window.__coachReadyChecks = []
      window.addEventListener('message', (event) => {
        const frame = document.querySelector('iframe[title="Coach workspace"]')
        if (
          event.origin !== location.origin ||
          event.source !== frame?.contentWindow ||
          event.data?.type !== 'wsp-coach-ready'
        )
          return
        window.__coachReadyChecks.push({
          composer: !!frame.contentDocument?.querySelector('.coach-composer-input'),
          hidden: getComputedStyle(frame).visibility === 'hidden',
          inert: frame.inert,
        })
      })
    })
    const page = await context.newPage()
    await page.goto(`${origin}/WSP%20Interview%20Prep.html#/ask`)
    await page.getByRole('status').filter({ hasText: 'Loading the Coach' }).waitFor()
    const iframe = page.locator('iframe[title="Coach workspace"]')
    assert.deepEqual(
      await iframe.evaluate((element) => ({
        hidden: getComputedStyle(element).visibility === 'hidden',
        inert: element.inert,
      })),
      { hidden: true, inert: true },
    )
    release()
    await page.locator('.module-workspace:not([data-loading]) iframe').waitFor({ state: 'visible' })
    assert.deepEqual(await page.evaluate(() => window.__coachReadyChecks), [
      { composer: true, hidden: true, inert: true },
    ])
    await page.evaluate(() => {
      window.__coachFrame = document.querySelector('iframe[title="Coach workspace"]')
      window.__coachWindow = window.__coachFrame.contentWindow
    })
    const input = page
      .frameLocator('iframe[title="Coach workspace"]')
      .locator('.coach-composer-input')
      .first()
    const draft = `Synthetic retained Coach draft ${width}`
    await input.fill(draft)
    const warmMs = []
    for (let cycle = 0; cycle < 3; cycle++) {
      await page.evaluate(() => {
        location.hash = '#/mock-interviews'
      })
      await page.getByRole('heading', { name: 'All interviews', exact: true }).waitFor()
      assert.equal(await iframe.count(), 1, 'Visited Coach iframe stays mounted')
      assert.equal(
        await iframe.evaluate(
          (element) =>
            element.inert &&
            element.closest('section').inert &&
            getComputedStyle(element).visibility === 'hidden',
        ),
        true,
      )
      await page.evaluate(() => {
        window.__coachReturnMs = null
        {
          const start = performance.now()
          const measure = () => {
            const frame = document.querySelector('iframe[title="Coach workspace"]')
            const composer = frame?.contentDocument?.querySelector('.coach-composer-input')
            if (
              !frame?.inert &&
              !frame.closest('section').inert &&
              composer?.getBoundingClientRect().height > 0 &&
              getComputedStyle(frame).visibility === 'visible'
            ) {
              requestAnimationFrame(() => {
                window.__coachReturnMs = performance.now() - start
              })
            } else requestAnimationFrame(measure)
          }
          requestAnimationFrame(measure)
        }
        location.hash = '#/ask'
      })
      await page.waitForFunction(() => window.__coachReturnMs !== null)
      warmMs.push(Math.round(await page.evaluate(() => window.__coachReturnMs)))
      assert.equal(
        await page.evaluate(
          () =>
            window.__coachFrame === document.querySelector('iframe[title="Coach workspace"]') &&
            window.__coachWindow === window.__coachFrame.contentWindow,
        ),
        true,
        'Same iframe and browsing context return',
      )
      assert.equal(await input.inputValue(), draft, 'Draft survives each return')
      assert.equal(requests, 1, 'Warm return does not request the Coach document')
      assert.equal(await page.locator('.coach-loading-skeleton').count(), 0)
    }
    assert.equal(requests, 1)
    await page.screenshot({ path: `output/playwright/coach-warm-return-${width}.png` })
    console.log(
      JSON.stringify({
        width,
        warmReturnMs: warmMs,
        coachDocumentRequests: requests,
        readiness: 'PASS',
        iframeIdentity: 'PASS',
        draft: 'PASS',
      }),
    )
    if (width === 1440) {
      const failed = await context.newPage()
      await failed.route('**/coach/?view=coach', (route) =>
        route.fulfill({
          status: 503,
          contentType: 'text/plain',
          body: 'Synthetic unavailable Coach',
        }),
      )
      await failed.clock.install()
      await failed.goto(`${origin}/WSP%20Interview%20Prep.html#/ask`)
      await failed.getByRole('status').filter({ hasText: 'Loading the Coach' }).waitFor()
      assert.equal(
        await failed
          .locator('iframe[title="Coach workspace"]')
          .evaluate(
            (element) => element.inert && getComputedStyle(element).visibility === 'hidden',
          ),
        true,
      )
      await failed.clock.fastForward(15001)
      await failed.getByRole('heading', { name: 'Coach is not connected', exact: true }).waitFor()
      assert.equal(
        await failed
          .locator('iframe[title="Coach workspace"]')
          .evaluate(
            (element) => element.inert && getComputedStyle(element).visibility === 'hidden',
          ),
        true,
      )
      console.log(
        'PASS: failed Coach keeps the loading skeleton, then offers timeout recovery without revealing its iframe.',
      )
      await failed.close()
    }
    await context.close()
  }
} finally {
  await browser.close()
}
