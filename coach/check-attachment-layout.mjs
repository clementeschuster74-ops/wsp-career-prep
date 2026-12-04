// Local-only regression for short embedded Coach menus; no live provider calls.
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
  for (const [width, height] of [
    [844, 390],
    [720, 450],
    [320, 740],
    [390, 844],
    [430, 932],
    [1440, 900],
  ])
    for (const theme of ['light', 'dark']) {
      const context = await browser.newContext({
        viewport: { width, height },
        reducedMotion: 'reduce',
      })
      await context.addInitScript((t) => localStorage.setItem('theme', t), theme)
      await context.route('**/*', (route) =>
        new URL(route.request().url()).origin !== origin || route.request().method() === 'POST'
          ? route.abort()
          : route.continue(),
      )
      const page = await context.newPage()
      await page.goto(`${origin}/WSP%20Interview%20Prep.html#/ask`)
      const iframe = page.locator('iframe[title="Coach workspace"][aria-hidden="false"]')
      await iframe.waitFor()
      const frame = await (await iframe.elementHandle()).contentFrame()
      const input = frame.locator('.coach-composer-input').first()
      const draft = 'Synthetic draft: preserve this while choosing question context.'
      await input.fill(draft)
      await frame.locator('.coach-add-context').click()
      const menu = frame.locator('.coach-attachment-popover')
      await menu.waitFor()
      const fits = async () => {
        const box = await menu.evaluate((e) => ({
          top: e.getBoundingClientRect().top,
          bottom: e.getBoundingClientRect().bottom,
          height: innerHeight,
        }))
        assert.ok(
          box.top >= 0 && box.bottom <= box.height,
          `${width}/${theme}: complete menu fits iframe: ${JSON.stringify(box)}`,
        )
      }
      await fits()
      assert.deepEqual(
        await menu.getByRole('menuitem').locator('strong').allInnerTexts(),
        ['Add files', 'Attach question'],
        'Web search is native to answers, not a menu item',
      )
      await page.screenshot({ path: `output/ui-polish/attachment-fixed-${width}-${theme}.png` })
      const files = menu.getByRole('menuitem').filter({ hasText: 'Add files' })
      await files.focus()
      await page.keyboard.press('ArrowDown')
      await page.keyboard.press('Enter')
      const search = frame.getByRole('searchbox', { name: 'Search questions', exact: true })
      await search.fill('depreciation')
      await fits()
      const attach = menu.locator('.coach-question-chooser-results button:not(:disabled)').first()
      await attach.waitFor()
      await attach.scrollIntoViewIfNeeded()
      assert.ok(
        await attach.evaluate((e) => {
          const r = e.getBoundingClientRect()
          return (
            document.elementFromPoint(r.x + r.width / 2, r.y + r.height / 2)?.closest('button') ===
            e
          )
        }),
        'A real question can be reached and selected',
      )
      await attach.click()
      await menu.waitFor({ state: 'detached' })
      assert.equal(await input.inputValue(), draft)
      await frame.locator('.coach-add-context').click()
      await menu.waitFor()
      await page.keyboard.press('Escape')
      await menu.waitFor({ state: 'detached' })
      // Focus comes back a frame after the menu goes.
      await frame.waitForFunction(() => document.activeElement?.matches('.coach-add-context'))
      console.log(
        `PASS ${width}x${height}/${theme}: menu bounds, keyboard question search/attachment, draft and Escape focus`,
      )
      await context.close()
    }
} finally {
  await browser.close()
}
