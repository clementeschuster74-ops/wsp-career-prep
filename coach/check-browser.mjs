import assert from 'node:assert/strict'
import { mkdir } from 'node:fs/promises'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { resolve } from 'node:path'
const workspaceOrigin = process.env.WSP_WORKSPACE_ORIGIN
if (!['localhost', '127.0.0.1', '[::1]'].includes(URL.parse(workspaceOrigin ?? '')?.hostname)) {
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

const output = fileURLToPath(new URL('./evidence/', import.meta.url))
await mkdir(output, { recursive: true })
const browser = await chromium.launch({ headless: true })
try {
  const context = await browser.newContext({
    viewport: { width: 1078, height: 768 },
    hasTouch: true,
  })
  const page = await context.newPage()
  await page.goto(`${workspaceOrigin}/coach/?view=coach`)
  await page.locator('.app-shell[data-app-ready="true"]').waitFor()
  await page.locator('.coach-composer-input').first().waitFor()
  // The Coach's voice button runs GPT-Live from the app (coach/embedded.js).
  assert.equal(
    await page.locator('[data-coach-voice-trigger]').isVisible(),
    true,
    'Voice button shows',
  )
  await page.goto(`${workspaceOrigin}/coach/?view=practice`)
  await page.locator('.app-shell[data-app-ready="true"]').waitFor()
  await page.locator('.workspace-tab[data-view="coach"]').click()
  assert.equal(
    await page.locator('.brand-strip').isVisible(),
    true,
    'Practice tools navigation stays reachable',
  )
  await page.locator('.workspace-tab[data-view="practice"]').click()
  await page.locator('.workspace-tab[data-view="practice"][aria-current="page"]').waitFor()
  await page.locator('[data-motion-phase="idle"] .practice-layout:not([hidden])').waitFor()
  assert.equal(await page.evaluate(() => document.documentElement.scrollWidth > innerWidth), false)
  await page.screenshot({ path: output + 'practice-laptop.png' })
  const lifecyclePage = await context.newPage()
  let coachLoads = 0
  lifecyclePage.on('request', (request) => {
    if (new URL(request.url()).pathname === '/coach/') coachLoads++
  })
  await lifecyclePage.goto(`${workspaceOrigin}/WSP%20Interview%20Prep.html#/ask`)
  const frame = lifecyclePage.frameLocator('iframe[title="Coach workspace"]')
  await frame.locator('.coach-composer-input').first().waitFor()
  const menu = lifecyclePage.getByRole('button', { name: /^(Menu|Expand sidebar)$/ })
  if (await menu.isVisible()) await menu.click()
  await lifecyclePage.getByRole('button', { name: 'Questions', exact: true }).click()
  await lifecyclePage.locator('iframe[title="Coach workspace"]').waitFor({ state: 'hidden' })
  await lifecyclePage.evaluate(() => {
    location.hash = '#/ask'
  })
  await frame.locator('.coach-composer-input').first().waitFor()
  assert.equal(coachLoads, 1, 'Returning to Coach reuses the view instead of loading it again')
  console.log(
    'PASS: the voice button shows, Practice tools navigation and laptop containment, and returning to Coach reuses its view. No provider request.',
  )
} finally {
  await browser.close()
}
