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
const rgb = (value) =>
  value.startsWith('#')
    ? (value.length === 4
        ? value
            .slice(1)
            .split('')
            .map((part) => part + part)
            .join('')
        : value.slice(1)
      )
        .match(/../g)
        .map((part) => parseInt(part, 16))
    : value
        .match(/[\d.]+/g)
        .slice(0, 3)
        .map((part) => Number(part) * (value.startsWith('color(srgb') ? 255 : 1))
const luminance = (value) =>
  rgb(value)
    .map((part) => part / 255)
    .map((part) => (part <= 0.04045 ? part / 12.92 : ((part + 0.055) / 1.055) ** 2.4))
    .reduce((sum, part, index) => sum + part * [0.2126, 0.7152, 0.0722][index], 0)
const contrast = (a, b) =>
  (Math.max(luminance(a), luminance(b)) + 0.05) / (Math.min(luminance(a), luminance(b)) + 0.05)
await mkdir('output/coach-menu', { recursive: true })
const browser = await chromium.launch({ headless: true })
try {
  for (const width of [1440, 320, 390, 430])
    for (const theme of ['dark', 'light']) {
      const context = await browser.newContext({
        viewport: { width, height: 900 },
        reducedMotion: 'reduce',
      })
      await context.route('**/*', (route) =>
        new URL(route.request().url()).origin !== origin || route.request().method() === 'POST'
          ? route.abort()
          : route.continue(),
      )
      await context.addInitScript(() => {
        const originalFetch = window.fetch.bind(window)
        window.fetch = async (input, options) => {
          const url = new URL(input instanceof Request ? input.url : input, location.href)
          if (url.pathname !== '/coach-api/coach' || options?.method !== 'POST')
            return originalFetch(input, options)
          const request = JSON.parse(options.body)
          return new Response(
            [
              { type: 'start', requestId: request.requestId, messageId: 'synthetic-menu-response' },
              { type: 'delta', text: 'Start with the cash flows, then discount them to today.' },
              { type: 'reference', questionId: request.questionContexts[0].questionId },
              { type: 'done', finishReason: 'complete' },
            ]
              .map((event) => JSON.stringify(event) + '\n')
              .join(''),
            { headers: { 'Content-Type': 'application/x-ndjson' } },
          )
        }
      })
      await context.addInitScript((theme) => localStorage.setItem('theme', theme), theme)
      const host = await context.newPage()
      await host.goto(`${origin}/WSP%20Interview%20Prep.html#/ask`)
      await host.locator('iframe[src*="/coach/"]').waitFor()
      const page = await host
        .locator('iframe[src*="/coach/"]')
        .elementHandle()
        .then((element) => element.contentFrame())
      await page.locator('.coach-composer-input').first().waitFor()
      await page.waitForFunction(
        (theme) => document.querySelector('.app-shell').dataset.theme === theme,
        theme,
      )
      await page.locator('.coach-add-context').click()
      await page
        .locator('.coach-attachment-popover')
        .getByRole('menuitem')
        .filter({ hasText: 'Attach question' })
        .click()
      await page
        .getByRole('searchbox', { name: 'Search questions', exact: true })
        .fill('depreciation')
      await page.locator('.coach-question-chooser-results button:not(:disabled)').first().click()
      await page.locator('.coach-question-answer-toggle').click()
      const answerTab = page.locator('.coach-question-answer-tabs > button[aria-selected="true"]')
      await answerTab.waitFor()
      const tabColors = await answerTab.evaluate((element) => ({
        color: getComputedStyle(element).color,
        background: getComputedStyle(element).backgroundColor,
      }))
      assert.ok(
        contrast(tabColors.color, tabColors.background) >= 4.5,
        'Selected answer tab has readable themed text',
      )
      await page.locator('.coach-question-answer-toggle').click()
      await page.locator('.coach-composer-input').first().fill('Explain this synthetic example.')
      await page.locator('.coach-send').click()
      await page.locator('.coach-message[data-status="complete"][data-role="assistant"]').waitFor()
      const sources = page.locator('.coach-response-sources-button')
      await sources.waitFor()
      const sourceColor = await sources.evaluate((element) => ({
        color: getComputedStyle(element).color,
        expected: getComputedStyle(element).getPropertyValue('--link').trim(),
      }))
      await host.screenshot({ path: `output/coach-menu/sources-${width}-${theme}.png` })
      await sources.click()
      const backdrop = await page
        .locator('.coach-sources-backdrop')
        .evaluate((element) => getComputedStyle(element).backgroundColor)
      const [backdropRed, backdropGreen, backdropBlue] = rgb(backdrop)
      assert.ok(
        backdropBlue <= Math.max(backdropRed, backdropGreen),
        'Sources overlay is neutral, not navy',
      )
      const sourceRow = page.locator('.coach-sources-drawer .coach-source-row').first()
      await sourceRow.hover()
      const sourceHover = await sourceRow.evaluate((element) => ({
        color: getComputedStyle(element).color,
        background: getComputedStyle(element).backgroundColor,
        expected: getComputedStyle(element).getPropertyValue('--surface-3').trim(),
      }))
      await host.screenshot({ path: `output/coach-menu/source-drawer-${width}-${theme}.png` })
      assert.deepEqual(
        rgb(sourceColor.color),
        rgb(sourceColor.expected),
        'Sources use the shared action color',
      )
      assert.deepEqual(
        rgb(sourceHover.background),
        rgb(sourceHover.expected),
        'Source hover uses a themed surface',
      )
      assert.ok(
        contrast(sourceHover.color, sourceHover.background) >= 4.5,
        'Source hover remains readable',
      )
      await host.keyboard.press('Escape')
      await page.locator('.coach-sources-drawer').waitFor({ state: 'detached' })
      const trigger = page.locator('.coach-response-menu-wrap > button')
      await trigger.click()
      const menu = page.locator('.coach-response-menu')
      await menu.waitFor()
      const checkMenu = async (locator, label) => {
        const colors = await locator.evaluate((element) => {
          const style = getComputedStyle(element)
          return {
            background: style.backgroundColor,
            surface: style.getPropertyValue('--shell').trim(),
          }
        })
        assert.deepEqual(
          rgb(colors.background),
          rgb(colors.surface),
          `${label} uses the neutral theme surface`,
        )
        for (const item of await locator
          .locator('[role="menuitem"]:not(:disabled):not([aria-disabled="true"])')
          .all()) {
          const ink = await item.evaluate((element) => getComputedStyle(element).color)
          assert.ok(
            contrast(ink, colors.background) >= 4.5,
            `${label} readable text: ${ink} on ${colors.background}`,
          )
        }
        return colors.background
      }
      const background = await checkMenu(menu, 'Response menu')
      const timestamp = await menu
        .locator('time')
        .evaluate((element) => getComputedStyle(element).color)
      assert.ok(contrast(timestamp, background) >= 4.5, 'Timestamp has readable contrast')
      const item = menu.getByRole('menuitem').first()
      await item.hover()
      await page.waitForTimeout(200)
      const hover = await item.evaluate((element) => ({
        background: getComputedStyle(element).backgroundColor,
        color: getComputedStyle(element).color,
        surface: getComputedStyle(element).getPropertyValue('--surface-3').trim(),
      }))
      assert.deepEqual(
        rgb(hover.background),
        rgb(hover.surface),
        'Response hover uses neutral theme surface',
      )
      assert.ok(contrast(hover.color, hover.background) >= 4.5)
      await item.focus()
      await host.keyboard.press('ArrowDown')
      assert.ok(
        await menu.evaluate((element) => element.contains(document.activeElement)),
        'Keyboard remains inside response menu',
      )
      await host.screenshot({ path: `output/coach-menu/response-${width}-${theme}.png` })
      await host.keyboard.press('Escape')
      await menu.waitFor({ state: 'detached' })
      assert.ok(
        await trigger.evaluate((element) => element === document.activeElement),
        'Escape restores response trigger focus',
      )
      await page.locator('.coach-add-context').click()
      const attachment = page.locator('.coach-attachment-popover')
      await attachment.waitFor()
      await checkMenu(attachment, 'Attachment menu')
      await attachment.getByRole('menuitem').filter({ hasText: 'Attach question' }).click()
      await attachment.locator('.coach-question-chooser').waitFor()
      await checkMenu(attachment, 'Nested question chooser')
      await host.keyboard.press('Escape')
      await attachment.waitFor({ state: 'detached' })
      const historyToggle = page
        .locator('.coach-control-rail > button[aria-controls="coach-chat-list"]')
        .first()
      if ((await historyToggle.getAttribute('aria-expanded')) !== 'true')
        await historyToggle.click()
      const activeRow = page.locator('.coach-history-row[data-active="true"]')
      await activeRow.waitFor()
      const checkSelection = async () => {
        const colors = await activeRow.evaluate((element) => {
          const style = getComputedStyle(element)
          return {
            background: style.backgroundColor,
            surface: style.getPropertyValue('--surface-3').trim(),
          }
        })
        assert.deepEqual(
          rgb(colors.background),
          rgb(colors.surface),
          'Selected chat uses the shared green-tinted surface, not edition blue',
        )
        for (const label of await activeRow.locator('strong, time').all()) {
          assert.ok(
            contrast(
              await label.evaluate((element) => getComputedStyle(element).color),
              colors.background,
            ) >= 4.5,
            'Selected chat title and timestamp remain readable',
          )
        }
        assert.equal(
          await activeRow.locator('.coach-chat-select').getAttribute('aria-current'),
          'page',
        )
      }
      await host.screenshot({ path: `output/coach-menu/selected-history-${width}-${theme}.png` })
      await checkSelection()
      await activeRow.hover()
      await checkSelection()
      await activeRow.locator('.coach-history-pin-trigger').click()
      assert.equal(
        await activeRow.locator('.coach-history-pin-trigger').getAttribute('aria-pressed'),
        'true',
      )
      await checkSelection()
      const historyTrigger = page.locator('.coach-history-menu-trigger').first()
      await historyTrigger.click()
      const history = page.locator('.coach-history-menu')
      await history.waitFor()
      await checkMenu(history, 'History menu')
      const separator = await history.locator('[role="separator"]').evaluate((element) => ({
        color: getComputedStyle(element).backgroundColor,
        expected: getComputedStyle(element).getPropertyValue('--line').trim(),
      }))
      assert.deepEqual(
        rgb(separator.color),
        rgb(separator.expected),
        'History separator uses the shared border token',
      )
      await host.keyboard.press('Escape')
      await history.waitFor({ state: 'detached' })
      await page.waitForFunction(() =>
        document.activeElement?.classList.contains('coach-history-menu-trigger'),
      )
      const closeHistory = page.locator('.coach-history-close:visible')
      await host.keyboard.press('Tab')
      await closeHistory.focus()
      assert.ok(
        await closeHistory.evaluate((element) => element.matches(':focus-visible')),
        'Close is reached with keyboard navigation',
      )
      const focus = await closeHistory.evaluate((element) => {
        const style = getComputedStyle(element)
        return {
          color: style.outlineColor,
          expected: style.getPropertyValue('--focus-ring').trim(),
          width: style.outlineWidth,
        }
      })
      assert.deepEqual(
        rgb(focus.color),
        rgb(focus.expected),
        'Close focus uses the host theme, not edition blue',
      )
      assert.ok(parseFloat(focus.width) >= 2, 'Keyboard focus stays visible')
      await closeHistory.click()
      await page.locator('.coach-composer-input').first().fill('Retain the theme-check draft.')
      await host.evaluate(() => {
        location.hash = '#/coach'
      })
      await host.evaluate(() => {
        location.hash = '#/ask'
      })
      assert.equal(
        await page.locator('.coach-composer-input').first().inputValue(),
        'Retain the theme-check draft.',
      )
      await historyToggle.click()
      await checkSelection()
      assert.equal(
        await page.evaluate(() => document.documentElement.scrollWidth > innerWidth),
        false,
      )
      console.log(
        `PASS ${width}px ${theme}: themed selection/hover/focus, pin, response/history/attachment menus, nested chooser, readable text, keyboard/Escape, retained draft; synthetic response only`,
      )
      await context.close()
    }
} finally {
  await browser.close()
}
