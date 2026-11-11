// Layout-only regression: isolated storage, no microphone, provider or account requests.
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
const browser = await chromium.launch({ headless: true })
const output = resolve('output/resume-polish')
await mkdir(output, { recursive: true })
const draft = 'Synthetic longer draft retained during resizing and navigating. '.repeat(6)
const failures = []
try {
  for (const theme of ['light', 'dark']) {
    const context = await browser.newContext({
      viewport: { width: 1440, height: 900 },
      reducedMotion: 'reduce',
    })
    await context.addInitScript((value) => localStorage.setItem('theme', value), theme)
    await context.route('**/*', (route) => {
      const url = new URL(route.request().url())
      if (url.origin !== origin) return route.abort()
      if (url.pathname.startsWith('/api/') && url.pathname !== '/api/bootstrap') {
        return route.fulfill({
          status: 503,
          json: { error: { message: 'Provider requests disabled in layout regression.' } },
        })
      }
      return route.continue()
    })
    const page = await context.newPage(),
      errors = []
    page.on('pageerror', (error) => errors.push(error.message))
    await page.goto(`${origin}/WSP%20Interview%20Prep.html#/resume-builder`)
    const frame = page.frameLocator('iframe[title="Resume Builder workspace"]')
    await frame.locator('#startup-status').waitFor({ state: 'hidden' })
    await frame.locator(`html[data-wsp-theme="${theme}"]`).waitFor()
    await frame.locator('[data-library-open]').first().click()
    const paper = await frame.locator('#preview').textContent()
    await frame.locator('#tab-ai').click()
    await frame.locator('#coach-input').fill(draft)
    for (const [width, height] of [
      [1440, 900],
      [320, 844],
      [390, 844],
      [430, 844],
      [844, 390],
      [720, 450],
    ]) {
      await page.setViewportSize({ width, height })
      await frame
        .locator('body')
        .evaluate(
          () =>
            new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve))),
        )
      const metrics = await frame.locator('.coach-composer-actions').evaluate((actions) => {
        const rect = actions.getBoundingClientRect(),
          dock = actions.closest('.coach-composer-dock').getBoundingClientRect()
        return {
          bottom: rect.bottom,
          top: rect.top,
          dockTop: dock.top,
          dockBottom: dock.bottom,
          viewport: innerHeight,
          horizontalOverflow: document.documentElement.scrollWidth > innerWidth,
        }
      })
      await page.screenshot({
        path: resolve(output, `composer-${width}x${height}-${theme}.png`),
        animations: 'disabled',
      })
      if (
        metrics.bottom > Math.min(metrics.viewport, metrics.dockBottom) + 1 ||
        metrics.top < metrics.dockTop - 1
      ) {
        failures.push(
          `${width}x${height} ${theme}: composer actions clipped (${JSON.stringify(metrics)})`,
        )
      }
      assert.equal(metrics.horizontalOverflow, false)
      assert.equal(
        await frame.locator('#coach-input').inputValue(),
        draft,
        'Resizing keeps the entire unsent draft',
      )
      assert.equal(
        await frame.locator('#preview').textContent(),
        paper,
        'Layout changes preserve document content',
      )
    }
    assert.deepEqual(errors, [])
    await context.close()
  }
  assert.deepEqual(failures, [], 'Composer controls remain visible without an extra scroll')
  console.log(
    'PASS: composer controls, draft and paper content at 1440×900, 320/390/430×844, 844×390 and 720×450 in both themes. Isolated storage; no providers or microphone.',
  )
} finally {
  await browser.close()
}
