// Local, isolated browser regression: overlays must own focus, then restore it.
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
await mkdir('output/ui-polish', { recursive: true })
const browser = await chromium.launch({ headless: true })
try {
  for (const width of [320, 390, 430, 720, 844, 1440])
    for (const theme of ['light', 'dark']) {
      const context = await browser.newContext({
        viewport: { width, height: width === 844 ? 390 : width === 720 ? 450 : 900 },
        reducedMotion: 'reduce',
      })
      await context.addInitScript((theme) => localStorage.setItem('theme', theme), theme)
      const page = await context.newPage()
      await page.goto(`${origin}/WSP%20Interview%20Prep.html#/questions/ACC-1`)
      const contents = page.getByRole('button', { name: 'Contents', exact: true })
      await contents.waitFor()
      const progress = await page.evaluate(() => localStorage.getItem('question-progress'))
      for (const name of ['Search your study history', 'Contents']) {
        await contents.focus()
        if (name === 'Contents') await contents.click()
        else await page.keyboard.press('Meta+k')
        const dialog = page.getByRole('dialog', { name, exact: true })
        await dialog.waitFor()
        // Exercise the actual boundaries, including Shift+Tab from the first control.
        const controls = dialog.locator('button:not(:disabled), input, select')
        await controls.first().focus()
        await page.keyboard.press('Shift+Tab')
        assert.ok(
          await dialog.evaluate((e) => e.contains(document.activeElement)),
          `${width}/${theme}/${name}: reverse focus stays in dialog`,
        )
        await controls.last().focus()
        await page.keyboard.press('Tab')
        assert.ok(
          await dialog.evaluate((e) => e.contains(document.activeElement)),
          `${width}/${theme}/${name}: forward focus stays in dialog`,
        )
        await page.screenshot({
          path: `output/ui-polish/modal-${name === 'Contents' ? 'contents' : 'search'}-${width}-${theme}.png`,
        })
        await page.keyboard.press('Escape')
        await dialog.waitFor({ state: 'detached' })
        assert.ok(
          await contents.evaluate((e) => e === document.activeElement),
          'Dismissal restores original focus',
        )
        assert.equal(
          await page.evaluate(() => localStorage.getItem('question-progress')),
          progress,
          'Opening/dismissing never changes progress',
        )
      }
      await page.keyboard.press('Meta+k')
      const search = page.getByRole('dialog', { name: 'Search your study history' })
      await search
        .getByRole('textbox', { name: 'Search', exact: true })
        .fill('No synthetic matches 987654')
      await search
        .getByText('No study sessions, conversations or mock interviews match.', { exact: true })
        .waitFor()
      await search.getByRole('button', { name: 'Close search', exact: true }).click()
      await search.waitFor({ state: 'detached' })
      await contents.focus()
      await page.keyboard.press('Meta+k')
      await search.waitFor()
      await page.mouse.click(4, 4)
      await search.waitFor({ state: 'detached' })
      assert.ok(
        await contents.evaluate((e) => e === document.activeElement),
        'Backdrop dismissal restores original focus',
      )
      await contents.click()
      const drawer = page.getByRole('dialog', { name: 'Contents', exact: true })
      await drawer.getByRole('searchbox').fill('debt')
      await drawer
        .locator('button')
        .filter({ hasText: /company raises \$100 of debt/ })
        .first()
        .click()
      await drawer.waitFor({ state: 'detached' })
      assert.match(page.url(), /questions\/ACC-/)
      assert.equal(
        await page.evaluate(() => document.documentElement.scrollWidth > innerWidth),
        false,
      )
      console.log(
        `PASS ${width}/${theme}: modal boundaries, Escape, focus restoration, empty search, touch close, contents navigation, unchanged progress`,
      )
      await context.close()
    }
} finally {
  await browser.close()
}
