import assert from 'node:assert/strict'
import { mkdir } from 'node:fs/promises'
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
import { execFileSync } from 'node:child_process'
const origin = process.env.WSP_WORKSPACE_ORIGIN
if (!['localhost', '127.0.0.1', '[::1]'].includes(URL.parse(origin ?? '')?.hostname)) {
  console.error(
    'Set WSP_WORKSPACE_ORIGIN to a running local workspace, e.g. http://127.0.0.1:<spare port>',
  )
  process.exit(1)
}
const source =
  process.env.WSP_RESUME_SOURCE || resolve(import.meta.dirname, '../.workspace-runtime/resume')
// Verify a selective release without accidentally testing unrelated working-tree CSS.
const stagedCss = process.env.WSP_VERIFY_STAGED_ADAPTER
  ? execFileSync('git', ['show', ':resume-builder/embedded.css'], { encoding: 'utf8' })
  : null
const { chromium } = await import(
  pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs'))
)
const output = resolve('output/design-contrast')
await mkdir(output, { recursive: true })
const browser = await chromium.launch({ headless: true })
try {
  for (const width of [1440, 390])
    for (const theme of ['dark', 'light']) {
      const context = await browser.newContext({
        viewport: { width, height: 1000 },
        reducedMotion: 'reduce',
      })
      // Only synthetic demo records in disposable storage. Never call an AI provider.
      await context.route('**/*', (route) =>
        route.request().method() === 'POST' ? route.abort() : route.continue(),
      )
      if (stagedCss)
        await context.route('**/resume-builder/embedded.css', (route) =>
          route.fulfill({ contentType: 'text/css', body: stagedCss }),
        )
      const page = await context.newPage()
      await page.goto(`${origin}/resume-builder/?theme=${theme}`)
      await page.locator('#startup-status').waitFor({ state: 'hidden', timeout: 30000 })
      await page.locator('[data-library-open]').first().click()
      await page.locator('#tab-design').click()
      await page.evaluate(
        (theme) => window.postMessage({ type: 'wsp-theme', theme }, location.origin),
        theme,
      )
      const sliders = page.locator('.design-slider-field input[type="range"]:visible')
      assert.ok((await sliders.count()) >= 4)
      const ratios = []
      for (let i = 0; i < 4; i++) {
        const slider = sliders.nth(i)
        await slider.scrollIntoViewIfNeeded()
        const geometry = await slider.evaluate((e) => {
          const b = e.getBoundingClientRect(),
            fraction = (Number(e.value) - Number(e.min)) / (Number(e.max) - Number(e.min))
          return {
            x: b.x + 12 + (b.width - 24) * fraction,
            y: b.y + b.height / 2,
            background: getComputedStyle(e.closest('.design-group')).backgroundColor,
          }
        })
        const png = await page.screenshot()
        const ratio = await page.evaluate(
          async ({ png, geometry }) => {
            const img = new Image()
            img.src = 'data:image/png;base64,' + png
            await img.decode()
            const canvas = document.createElement('canvas')
            canvas.width = img.width
            canvas.height = img.height
            const ctx = canvas.getContext('2d')
            ctx.drawImage(img, 0, 0)
            const foreground = [
              ...ctx.getImageData(Math.round(geometry.x), Math.round(geometry.y), 1, 1).data,
            ].slice(0, 3)
            const background = geometry.background
              .match(/[\d.]+/g)
              .slice(0, 3)
              .map(Number)
            const luminance = (rgb) =>
              rgb
                .map((n) => n / 255)
                .map((n) => (n <= 0.04045 ? n / 12.92 : ((n + 0.055) / 1.055) ** 2.4))
                .reduce((sum, n, i) => sum + n * [0.2126, 0.7152, 0.0722][i], 0)
            return (
              (Math.max(luminance(foreground), luminance(background)) + 0.05) /
              (Math.min(luminance(foreground), luminance(background)) + 0.05)
            )
          },
          { png: png.toString('base64'), geometry },
        )
        ratios.push(ratio)
        await page.screenshot({ path: resolve(output, `${theme}-${width}-slider-${i}.png`) })
        assert.ok(ratio >= 3, `${theme}/${width}/slider${i}: handle contrast ${ratio.toFixed(2)}:1`)
        const before = await slider.inputValue()
        await slider.press('ArrowRight')
        assert.notEqual(await slider.inputValue(), before, 'Keyboard adjustment works')
        await slider.press('ArrowLeft')
      }
      console.log(
        `PASS ${theme}/${width}: actual handle pixels ${ratios.map((n) => n.toFixed(1)).join(', ')}:1 and keyboard adjustment.`,
      )
      await context.close()
    }
} finally {
  await browser.close()
}
