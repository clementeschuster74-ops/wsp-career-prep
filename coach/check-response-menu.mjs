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
await mkdir('output/coach-menu', { recursive: true })
const browser = await chromium.launch({ headless: true })
try {
  for (const width of [1440, 390])
    for (const theme of ['light', 'dark']) {
      const context = await browser.newContext({
        viewport: { width, height: 900 },
        reducedMotion: 'reduce',
      })
      await context.addInitScript((theme) => {
        localStorage.setItem('theme', theme)
        const originalFetch = window.fetch.bind(window)
        let turn = 0
        window.fetch = async (input, options) => {
          const url = new URL(input instanceof Request ? input.url : input, location.href)
          if (url.pathname !== '/coach-api/coach' || options?.method !== 'POST')
            return originalFetch(input, options)
          const request = JSON.parse(options.body)
          const text =
            ++turn === 1
              ? 'This synthetic reply stays readable when the response menu opens.'
              : 'A longer synthetic answer to exercise the bottom of the transcript.\n\n'.repeat(30)
          return new Response(
            [
              { type: 'start', requestId: request.requestId, messageId: `synthetic-menu-${turn}` },
              { type: 'delta', text },
              { type: 'done', finishReason: 'complete' },
            ]
              .map((event) => JSON.stringify(event) + '\n')
              .join(''),
            { headers: { 'Content-Type': 'application/x-ndjson' } },
          )
        }
      }, theme)
      await context.route('**/*', (route) =>
        route.request().method() === 'POST' ? route.abort() : route.continue(),
      )
      const page = await context.newPage()
      await page.goto(`${origin}/WSP%20Interview%20Prep.html#/ask`)
      const iframe = page.locator('iframe[title="Coach workspace"]')
      await iframe.waitFor()
      const frame = await (await iframe.elementHandle()).contentFrame()
      const input = frame.locator('.coach-composer-input').first()
      await input.waitFor()
      for (const turn of [1, 2]) {
        await input.fill(`Synthetic menu check ${turn}`)
        await frame.locator('.coach-send').click()
        const answer = frame
          .locator('.coach-message[data-role="assistant"][data-status="complete"]')
          .nth(turn - 1)
        await answer.waitFor()
        const trigger = answer.locator('.coach-response-menu-wrap > button')
        await trigger.hover() // once it has stopped moving
        const closed = await trigger.boundingBox()
        await trigger.click()
        const menu = answer.getByRole('menu')
        await menu.waitFor()
        await page.waitForTimeout(100)
        const triggerBox = await trigger.boundingBox(),
          menuBox = await menu.boundingBox()
        const composer = await frame.locator('.coach-composer').first().boundingBox()
        assert.ok(
          menuBox.y >= triggerBox.y + triggerBox.height + 4,
          'Menu opens below the response actions',
        )
        assert.ok(
          menuBox.x >= 0 && menuBox.x + menuBox.width <= width,
          'Menu stays inside the screen',
        )
        assert.ok(
          menuBox.y + menuBox.height <= composer.y,
          'The whole menu shows above the composer',
        )
        await page.screenshot({ path: `output/coach-menu/below-${width}-${theme}-${turn}.png` })
        const items = menu.getByRole('menuitem')
        assert.ok((await items.count()) >= 1)
        await page.keyboard.press('End')
        assert.equal(await items.last().evaluate((el) => el === document.activeElement), true)
        await page.keyboard.press('Escape')
        assert.equal(await menu.count(), 0)
        assert.equal(await trigger.evaluate((el) => el === document.activeElement), true)
        assert.equal(await trigger.getAttribute('aria-expanded'), 'false')
        assert.deepEqual(await trigger.boundingBox(), closed, 'The conversation is back in place')
      }
      console.log(
        `PASS ${width} ${theme}: menu below the answer and above the composer, keyboard dismissal/focus, conversation back in place; synthetic replies only`,
      )
      await context.close()
    }
} finally {
  await browser.close()
}
