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
const { chromium } = await import(
  pathToFileURL(
    resolve(
      process.env.WSP_RESUME_SOURCE || resolve(import.meta.dirname, '../.workspace-runtime/resume'),
      'node_modules/playwright/index.mjs',
    ),
  )
)
await mkdir('output/mobile', { recursive: true })
const browser = await chromium.launch({ headless: true })
try {
  const context = await browser.newContext({
    viewport: { width: 320, height: 420 },
    reducedMotion: 'reduce',
  })
  await context.addInitScript(() => {
    localStorage.setItem('theme', 'dark')
    localStorage.setItem('drill-mode', 'chat')
  })
  await context.route('**/api/**', (route) =>
    route.request().method() === 'POST'
      ? route.fulfill({ status: 503, json: {} })
      : route.continue(),
  )
  const page = await context.newPage()
  const menu = async (name) => {
    await page.getByRole('button', { name: 'Menu', exact: true }).click()
    await page
      .getByRole('dialog', { name: 'Navigation', exact: true })
      .getByRole('button', { name, exact: true })
      .click()
  }
  for (const [route, label, section] of [
    ['sessions/bh-s-2', 'Your response', 'AI Coach'],
    ['questions/ACC-1?drill=1', 'Message', 'Question Bank'],
    ['mock-interviews/new', 'Message the coordinator', 'AI Coach'],
  ]) {
    await page.goto(`${origin}/WSP%20Interview%20Prep.html#/${route}`)
    const input = page.getByRole('textbox', { name: label, exact: true })
    const draft = `Unsent retained ${route}`
    await input.fill(draft)
    await menu('Progress')
    await page.getByRole('heading', { name: 'Progress', exact: true }).waitFor()
    await menu(section)
    // Returning to a question reopens its reading view; explicitly resume its chat drill.
    if (section === 'Question Bank')
      await page.getByRole('button', { name: 'Drill this question', exact: true }).click()
    await input.waitFor()
    assert.equal(await input.inputValue(), draft, `${route}: sidebar round trip`)
    await page.screenshot({ path: `output/mobile/retained-${section.replaceAll(' ', '-')}.png` })
    if (!route.startsWith('mock-interviews')) {
      await page.reload()
      if (section === 'Question Bank')
        await page.getByRole('button', { name: 'Drill this question', exact: true }).click()
      await input.waitFor()
      assert.equal(await input.inputValue(), draft, `${route}: reload in this tab`)
      await page.getByRole('button', { name: 'Send', exact: true }).click()
      assert.equal(await input.inputValue(), '')
    }
  }
  console.log(
    'PASS: unsent Study, drill and mock setup survive Progress navigation; tab-local Study/drill drafts also survive reload and clear on send. Isolated storage and offline providers.',
  )
} finally {
  await browser.close()
}
