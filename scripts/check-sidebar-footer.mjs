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
const browser = await chromium.launch({ headless: true })
await mkdir('output/mobile', { recursive: true })

try {
  for (const theme of ['light', 'dark'])
    for (const width of [430, 320, 390, 1440]) {
      const page = await browser.newPage({
        viewport: { width, height: 932 },
        reducedMotion: 'reduce',
      })
      await page.addInitScript((theme) => {
        localStorage.setItem('theme', theme)
        sessionStorage.setItem('welcomed', '1')
      }, theme)
      await page.goto(`${origin}/WSP%20Interview%20Prep.html#/home`)
      await page.getByRole('heading', { name: 'Progress', exact: true }).waitFor()
      if (width < 1000) await page.getByRole('button', { name: 'Menu', exact: true }).click()
      const themeControl = page.getByRole('switch', { name: 'Dark theme' })
      const demo = page.getByRole('button', { name: 'Demo progress', exact: true })
      const controls = [themeControl, demo]
      const boxes = await Promise.all(controls.map((control) => control.boundingBox()))
      const icons = await Promise.all(
        controls.map((control) => control.locator('svg').boundingBox()),
      )
      const centers = icons.map((icon) => icon.y + icon.height / 2)
      // Catches the flask remaining top-aligned when mobile expands its hit box to 44px.
      assert.ok(
        Math.max(...centers) - Math.min(...centers) <= 1,
        `Footer glyphs share one vertical center at ${width}px/${theme}: ${JSON.stringify(centers)}`,
      )
      boxes.forEach((box, index) =>
        assert.ok(
          Math.abs(box.y + box.height / 2 - centers[index]) <= 1,
          'Glyph is vertically centered inside its control',
        ),
      )
      if (width < 1000) {
        const themeHit = await themeControl.evaluate((element) => {
          const rect = element.getBoundingClientRect()
          const after = getComputedStyle(element, '::after')
          return {
            x: rect.x + parseFloat(after.left),
            width: rect.width - parseFloat(after.left) - parseFloat(after.right),
            height: rect.height - parseFloat(after.top) - parseFloat(after.bottom),
          }
        })
        const targets = [themeHit, ...boxes.slice(1)]
        targets.forEach((target) =>
          assert.ok(
            target.width >= 44 && target.height >= 44,
            'Every footer control has a 44px effective touch target',
          ),
        )
        targets.forEach((target, index) => {
          assert.ok(
            target.x >= 0 && target.x + target.width <= width,
            'Footer touch target remains inside viewport',
          )
          if (index)
            assert.ok(
              targets[index - 1].x + targets[index - 1].width <= target.x,
              'Footer touch targets do not overlap',
            )
        })
        assert.equal(
          boxes[1].x - boxes[0].x - boxes[0].width,
          boxes[2].x - boxes[1].x - boxes[1].width,
          'Footer control boxes retain consistent gaps',
        )
      } else {
        assert.deepEqual(
          boxes,
          [
            { x: 136, y: 888.5, width: 36, height: 20 },
            { x: 182, y: 890.5, width: 16, height: 16 },
            { x: 208, y: 890.5, width: 16, height: 16 },
          ],
          'Desktop footer geometry remains unchanged from the pre-fix artifact',
        )
      }
      const progressBefore = await page.evaluate(() => localStorage.getItem('question-progress'))
      await themeControl.focus()
      await page.keyboard.press('Space')
      assert.equal(await themeControl.getAttribute('aria-checked'), String(theme !== 'dark'))
      await page.keyboard.press('Space')
      assert.equal(await themeControl.getAttribute('aria-checked'), String(theme === 'dark'))
      await demo.focus()
      await page.keyboard.press('Enter')
      const popup = page.getByRole('menu', { name: 'Demo progress', exact: true })
      await popup.waitFor()
      const popupBox = await popup.boundingBox()
      assert.ok(
        popupBox.x >= 0 &&
          popupBox.x + popupBox.width <= width &&
          popupBox.y >= 0 &&
          popupBox.y + popupBox.height <= 932,
        `Demo popup is fully reachable: ${JSON.stringify(popupBox)}`,
      )
      if (width === 430)
        await page.screenshot({ path: `output/mobile/sidebar-footer-popup-430-${theme}.png` })
      await page.keyboard.press('Enter')
      assert.equal(await demo.getAttribute('aria-expanded'), 'false')
      assert.equal(
        await page.evaluate(() => localStorage.getItem('question-progress')),
        progressBefore,
        'Opening controls does not load or erase progress',
      )
      if (width === 430)
        await page.screenshot({ path: `output/mobile/sidebar-footer-430-${theme}.png` })
      await page.close()
    }
  console.log(
    'PASS: footer glyph alignment, mobile touch targets/spacing, keyboard theme and Demo controls, in-viewport popup and unchanged progress at 320/390/430px in both themes; 1440px desktop geometry preserved.',
  )
} finally {
  await browser.close()
}
