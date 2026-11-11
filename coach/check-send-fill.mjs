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
function contrast(first, second) {
  const luminance = (color) => {
    assert.match(color, /^rgb\(/, 'Contrast check expects opaque computed RGB colors')
    const channels = color.match(/[\d.]+/g).map((value) => {
      const channel = Number(value) / 255
      return channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4
    })
    return channels[0] * 0.2126 + channels[1] * 0.7152 + channels[2] * 0.0722
  }
  const values = [luminance(first), luminance(second)].sort((a, b) => a - b)
  return (values[1] + 0.05) / (values[0] + 0.05)
}
await mkdir('output/send-button', { recursive: true })
const browser = await chromium.launch({ headless: true })
try {
  for (const width of [1440, 390, 320, 430]) {
    const context = await browser.newContext({
      viewport: { width, height: 900 },
      reducedMotion: 'reduce',
    })
    await context.route('**/*', (route) =>
      new URL(route.request().url()).origin !== origin || route.request().method() === 'POST'
        ? route.abort()
        : route.continue(),
    )
    const page = await context.newPage()
    await page.goto(`${origin}/coach/?view=coach`)
    const input = page.locator('.coach-composer-input').first()
    const send = page.locator('.coach-send').first()
    await input.waitFor()
    const colors = () =>
      send.evaluate((button) => {
        const style = getComputedStyle(button)
        return { background: style.backgroundColor, border: style.borderTopColor, ink: style.color }
      })
    for (const theme of ['light', 'dark']) {
      await page.evaluate(
        (theme) => window.postMessage({ type: 'wsp-theme', theme }, location.origin),
        theme,
      )
      await page.waitForFunction(
        (theme) => document.querySelector('.app-shell').dataset.theme === theme,
        theme,
      )
      for (const value of ['', '   \n']) {
        await input.fill(value)
        assert.equal(await send.isDisabled(), true, 'Blank or whitespace stays disabled')
        assert.equal((await colors()).background, 'rgba(0, 0, 0, 0)', 'Empty Send remains unfilled')
      }
      await input.fill('Ready to send')
      assert.equal(await send.isDisabled(), false)
      const filled = await colors()
      assert.notEqual(filled.background, 'rgba(0, 0, 0, 0)', 'Send fills when text is ready')
      assert.equal(filled.background, filled.border, 'Filled state has one consistent surface')
      assert.ok(
        contrast(filled.background, filled.ink) >= 4.5,
        'Ready-to-send arrow has strong contrast against its fill',
      )
      const box = await send.boundingBox()
      assert.ok(box.width >= 44 && box.height >= 44, 'Touch target is preserved')
      const composer = page.locator('.coach-composer').filter({ has: input })
      const compact = await composer.boundingBox()
      // The native auto-growing textarea keeps its 48px minimum; do not override it.
      assert.ok(
        compact.height <= (width > 700 ? 60 : 112),
        `Compact composer height: ${compact.height}`,
      )
      await composer.screenshot({ path: `output/send-button/filled-${width}-${theme}.png` })
      await input.fill('First line')
      await input.press('Shift+Enter')
      await input.press('x')
      assert.equal(await input.inputValue(), 'First line\nx', 'Multiline editing still works')
      await input.fill('A longer draft that should wrap without hiding any controls. '.repeat(12))
      assert.ok(
        (await composer.boundingBox()).height > compact.height,
        'Composer grows with its text',
      )
      assert.equal(
        await page.evaluate(() => document.documentElement.scrollWidth > innerWidth),
        false,
      )
      for (const button of await composer.locator('button:visible').all()) {
        const control = await button.boundingBox()
        const bounds = await composer.boundingBox()
        assert.ok(control.width >= 44 && control.height >= 44, 'Every control remains touch sized')
        assert.ok(
          control.x >= bounds.x &&
            control.y >= bounds.y &&
            control.x + control.width <= bounds.x + bounds.width + 1 &&
            control.y + control.height <= bounds.y + bounds.height + 1,
          'Control stays inside growing composer',
        )
      }
      await input.fill('')
      assert.equal(await send.isDisabled(), true)
      assert.equal(
        (await colors()).background,
        'rgba(0, 0, 0, 0)',
        'Clearing text restores empty state',
      )
      console.log(
        `PASS ${width}px ${theme}: compact ${compact.height}px, ${contrast(filled.background, filled.ink).toFixed(2)}:1 Send contrast, multiline, wrapping, controls, empty/filled/cleared; no submission`,
      )
    }
    await context.close()
  }
} finally {
  await browser.close()
}
