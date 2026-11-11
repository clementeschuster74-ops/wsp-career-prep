// Isolated document-selection contrast check; no providers or saved user data.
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

const luminance = (value) =>
  value
    .match(/[\d.]+/g)
    .slice(0, 3)
    .map(Number)
    .map((v) => v / 255)
    .map((v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4))
    .reduce((sum, v, i) => sum + v * [0.2126, 0.7152, 0.0722][i], 0)
await mkdir('output/resume-selection', { recursive: true })
const browser = await chromium.launch()
try {
  for (const theme of ['dark', 'light']) {
    const context = await browser.newContext({
      viewport: { width: 1440, height: 900 },
      reducedMotion: 'reduce',
    })
    await context.addInitScript((t) => localStorage.setItem('theme', t), theme)
    await context.route('**/*', (route) => {
      const url = new URL(route.request().url())
      return url.origin !== origin ||
        (url.pathname.startsWith('/api/') && url.pathname !== '/api/bootstrap')
        ? route.abort()
        : route.continue()
    })
    const page = await context.newPage()
    await page.goto(`${origin}/WSP%20Interview%20Prep.html#/resume-builder`)
    const frame = page.frameLocator('iframe[title="Resume Builder workspace"]')
    await frame.locator('#startup-status').waitFor({ state: 'hidden' })
    await frame.locator('[data-library-open]').first().click()
    await frame.locator(`html[data-wsp-theme="${theme}"]`).waitFor()
    const paper = frame.locator('#preview')
    const text = await paper.textContent()
    const sample = await paper.evaluate((paper) => {
      const items = paper.querySelectorAll('li')
      const range = document.createRange()
      range.setStartBefore(items[0])
      range.setEndAfter(items[Math.min(5, items.length - 1)])
      const selection = window.getSelection()
      selection.removeAllRanges()
      selection.addRange(range)
      const style = getComputedStyle(items[0], '::selection')
      return {
        foreground: style.color,
        background: style.backgroundColor,
        selected: selection.toString(),
      }
    })
    await paper.screenshot({ path: `output/resume-selection/${theme}.png` })
    const a = luminance(sample.foreground),
      b = luminance(sample.background)
    const contrast = (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05)
    console.log({ theme, ...sample, selected: sample.selected.length, contrast })
    assert.ok(sample.selected.length > 100, 'Real document text is selected')
    assert.ok(contrast >= 4.5, 'Selected resume text meets readable contrast')
    assert.equal(await paper.textContent(), text, 'Selection does not alter document text')
    await context.close()
  }
} finally {
  await browser.close()
}
