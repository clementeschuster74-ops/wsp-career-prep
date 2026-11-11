import assert from 'node:assert/strict'
import { mkdir, writeFile } from 'node:fs/promises'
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
const output = resolve('output/resume-collapse')
await mkdir(output, { recursive: true })
const browser = await chromium.launch({ headless: true })
try {
  for (const [width, theme, reducedMotion] of [
    [1440, 'light', 'no-preference'],
    [1000, 'dark', 'no-preference'],
    [1440, 'dark', 'reduce'],
  ]) {
    const label = `${width}-${theme}-${reducedMotion}`
    const context = await browser.newContext({ viewport: { width, height: 900 }, reducedMotion })
    await context.addInitScript((theme) => localStorage.setItem('theme', theme), theme)
    const page = await context.newPage(),
      errors = []
    page.on('pageerror', (error) => errors.push(error.message))
    await page.goto(`${origin}/WSP%20Interview%20Prep.html#/resume-builder`)
    const frame = await (
      await page.locator('iframe[title="Resume Builder workspace"]').elementHandle()
    ).contentFrame()
    await frame.locator('#startup-status').waitFor({ state: 'hidden' })
    await frame.locator('[data-library-open]').first().click()
    await frame.locator('#editor-sections').waitFor()
    await frame.locator('#preview > .resume-section').first().click()
    await page.mouse.move(width - 20, 30)
    await frame.waitForFunction(
      () => localStorage.getItem('ai-resume-builder:team-demo:v1') !== null,
    )
    const saved = await frame.evaluate(() => localStorage.getItem('ai-resume-builder:team-demo:v1'))
    const content = await frame.locator('#preview').innerText()

    // Catch detached selection frames and tabs that snap independently of the outline.
    for (const action of ['collapse', 'expand', 'interrupt']) {
      const samples = await frame.evaluate(async (action) => {
        const rows = [],
          start = performance.now()
        let interrupted = false
        document.querySelector('#sidebar-toggle').click()
        await new Promise((resolve) => {
          const sample = () => {
            const now = performance.now() - start
            if (action === 'interrupt' && !interrupted && now > 80) {
              document.querySelector('#sidebar-toggle').click()
              interrupted = true
            }
            const panel = document.querySelector('#workspace-editor')
            const nav = document.querySelector('.workspace-navigation')
            const target = document.querySelector('#preview .is-selected')
            const outline = document.querySelector('#preview-selection-frame')
            const rect = target.getBoundingClientRect(),
              border = outline.getBoundingClientRect()
            const panelRect = panel.getBoundingClientRect(),
              navRect = nav.getBoundingClientRect()
            rows.push({
              time: Math.round(now),
              error: Math.max(
                ...['x', 'y', 'width', 'height'].map((key) => Math.abs(rect[key] - border[key])),
              ),
              outlineHidden: outline.hidden,
              panelWidth: panelRect.width,
              navWidth: navRect.width,
              tabOffset: navRect.x - panelRect.x,
              paperRatio:
                document.querySelector('#preview').getBoundingClientRect().width /
                document.querySelector('#preview').getBoundingClientRect().height,
            })
            if (now < 500) requestAnimationFrame(sample)
            else resolve()
          }
          requestAnimationFrame(sample)
        })
        return rows
      }, action)
      await writeFile(resolve(output, `${label}-${action}.json`), JSON.stringify(samples, null, 2))
      const maxError = Math.max(...samples.map((row) => row.error))
      assert.ok(
        maxError < 2,
        `${action}: selection detached from paper by ${maxError.toFixed(1)}px`,
      )
      assert.ok(
        samples.every((row) => !row.outlineHidden),
        `${action}: selection stays visible`,
      )
      assert.ok(
        samples.every((row) => row.panelWidth < 1 || row.navWidth > 0),
        `${action}: tabs and sections move together`,
      )
      assert.ok(
        samples.every((row) => row.panelWidth < 1 || Math.abs(row.tabOffset - 16) < 2),
        `${action}: tabs keep their panel inset`,
      )
      assert.ok(
        samples.every((row) => Math.abs(row.paperRatio - 8.5 / 11) < 0.001),
        `${action}: paper is not distorted`,
      )
      assert.equal(
        await frame.locator('#preview').innerText(),
        content,
        `${action}: document content unchanged`,
      )
      await page.screenshot({ path: resolve(output, `${label}-${action}.png`) })
      console.log(
        `PASS ${label} ${action}: selection error ${maxError.toFixed(2)}px; tabs synchronized; page proportions retained`,
      )
    }
    for (const action of ['collapse shell', 'expand shell']) {
      const maxError = await page.evaluate(async () => {
        const resume = document.querySelector(
          'iframe[title="Resume Builder workspace"]',
        ).contentDocument
        let error = 0
        const start = performance.now()
        document.querySelector('.sidebar-toggle').click()
        await new Promise((resolve) => {
          const sample = () =>
            requestAnimationFrame(() =>
              setTimeout(() => {
                const target = resume.querySelector('#preview .is-selected').getBoundingClientRect()
                const outline = resume
                  .querySelector('#preview-selection-frame')
                  .getBoundingClientRect()
                error = Math.max(error, Math.abs(target.x - outline.x))
                if (performance.now() - start < 350) sample()
                else resolve()
              }, 0),
            )
          sample()
        })
        return error
      })
      assert.ok(
        maxError < 2,
        `${action}: selection lags iframe resizing by ${maxError.toFixed(1)}px`,
      )
      console.log(`PASS ${label} ${action}: painted selection error ${maxError.toFixed(2)}px`)
    }
    assert.equal(
      await frame.evaluate(() => localStorage.getItem('ai-resume-builder:team-demo:v1')),
      saved,
      'Layout changes do not alter saved resumes',
    )
    assert.deepEqual(errors, [])
    await context.close()
  }
} finally {
  await browser.close()
}
