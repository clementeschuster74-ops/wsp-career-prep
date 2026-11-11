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
await mkdir('output/composers', { recursive: true })
const browser = await chromium.launch({ headless: true })
try {
  for (const width of [1440, 430, 390, 320])
    for (const theme of ['light', 'dark']) {
      const context = await browser.newContext({
        viewport: { width, height: 900 },
        reducedMotion: 'reduce',
      })
      await context.addInitScript((theme) => {
        localStorage.setItem('theme', theme)
        localStorage.setItem('drill-mode', 'chat')
      }, theme)
      // Check real UI/persistence with the application's honest offline provider fallback.
      await context.route('**/api/**', (route) => route.fulfill({ status: 503, json: {} }))
      const page = await context.newPage()
      const errors = []
      page.on('pageerror', (error) => errors.push(error.message))
      const open = async (route) => {
        await page.goto(`${origin}/WSP%20Interview%20Prep.html#${route}`)
        await page.locator('.app-sidebar').waitFor()
        const collapse = page.getByRole('button', { name: 'Collapse sidebar', exact: true })
        if (width < 800 && (await collapse.count())) await collapse.click()
      }
      const check = async (label, name) => {
        const input = page.getByRole('textbox', { name, exact: true })
        await input.waitFor()
        await input.fill('Synthetic composer draft')
        await input.press('Shift+Enter')
        await input.press('x')
        assert.ok((await input.inputValue()).includes('\n'), `${label}: multiline draft`)
        const styles = await input.evaluate((element) => {
          const inner = getComputedStyle(element),
            outer = getComputedStyle(element.closest('.ai-composer'))
          return {
            outline: inner.outlineStyle,
            border: inner.borderTopWidth,
            font: inner.fontSize,
            radius: outer.borderRadius,
            ring: outer.outlineStyle,
            ringColor: outer.outlineColor,
          }
        })
        assert.equal(styles.outline, 'none')
        assert.equal(styles.border, '0px')
        assert.equal(styles.radius, '22px')
        assert.equal(styles.ring, 'none')
        assert.equal(styles.font, '16px')
        const box = await input.boundingBox()
        assert.ok(
          box.width >= 110 && box.x + box.width <= width + 1,
          `${label}: usable narrow field`,
        )
        assert.equal(
          await page.evaluate(() => document.documentElement.scrollWidth > innerWidth),
          false,
          `${label}: no horizontal overflow`,
        )
        await page.screenshot({ path: `output/composers/${label}-${width}-${theme}.png` })
        return input
      }
      await open('/sessions/bh-s-2')
      const study = await check('study', 'Your response')
      await study.press('Enter')
      assert.equal(await study.inputValue(), '')
      await page.getByText('Synthetic composer draft x', { exact: true }).waitFor()
      await open('/mock-interviews/new')
      // Inside setup the mode is fixed: shown in the breadcrumb and as the composer's label
      assert.equal(
        await page
          .getByRole('navigation', { name: 'Breadcrumb' })
          .getByText('Mock', { exact: true })
          .isVisible(),
        true,
      )
      assert.equal(await page.getByTitle('The mode is set for this conversation').isVisible(), true)
      const coordinator = await check('mock', 'Message the coordinator')
      assert.equal(await page.getByRole('navigation', { name: 'Interview mode' }).count(), 0)
      await page.evaluate(() => {
        location.hash = '#/ask'
      })
      const embedded = page.frameLocator('iframe[title="Coach workspace"]')
      await embedded.locator('.coach-composer-input').first().waitFor()
      await page.evaluate(() => history.back())
      assert.ok(
        (await coordinator.inputValue()).includes('Synthetic composer draft'),
        'Mock draft survives explicit Coach round trip',
      )
      await open('/questions/ACC-1?drill=1')
      await check('drill', 'Message')
      assert.deepEqual(errors, [])
      await context.close()
    }
  console.log(
    'PASS: fixed mode in setup and study/mock/drill composers match in both themes at320/390/430/1440, no nested outline/overflow, multiline/send and mock draft retention. No provider calls.',
  )
} finally {
  await browser.close()
}
