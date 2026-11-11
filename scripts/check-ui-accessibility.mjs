// Focused local regression: phone icon targets, intermediate-width submenus and
// reduced-motion Study feedback. Disposable storage and synthetic providers only.
import assert from 'node:assert/strict'
import { mkdir, writeFile } from 'node:fs/promises'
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
const output = 'output/ui-accessibility',
  results = [],
  failures = []
await mkdir(output, { recursive: true })
const browser = await chromium.launch({ headless: true })
const check = (condition, message) => {
  if (!condition) failures.push(message)
}
try {
  for (const theme of ['light', 'dark'])
    for (const [width, height] of [
      [320, 700],
      [390, 844],
      [430, 932],
      [720, 450],
      [844, 390],
      [1024, 768],
    ]) {
      const context = await browser.newContext({
        viewport: { width, height },
        reducedMotion: 'reduce',
      })
      await context.addInitScript((theme) => {
        localStorage.setItem('theme', theme)
        sessionStorage.setItem('welcomed', '1')
      }, theme)
      await context.route('**/*', (route) => {
        const request = route.request()
        if (new URL(request.url()).origin !== origin) return route.abort()
        return request.method() === 'GET'
          ? route.continue()
          : route.fulfill({ status: 503, json: {} })
      })
      let release
      const held = new Promise((resolve) => {
        release = resolve
      })
      await context.route('**/api/session', async (route) => {
        await held
        await route.fulfill({ status: 503, json: {} }).catch(() => {})
      })
      const page = await context.newPage()
      page.on('pageerror', (error) => failures.push(`${width}/${theme}: ${error.message}`))
      try {
        await page.goto(`${origin}/WSP%20Interview%20Prep.html#/questions`)
        await page.getByRole('heading', { name: 'Questions', exact: true }).waitFor()
        if (width <= 430) {
          const targets = []
          for (const [route, name, search] of [
            ['questions', 'Clear search', 'Search all questions'],
            ['sessions', 'Clear search', 'Search all sessions'],
            ['home', 'How your level is worked out'],
            ['mock-interviews/new', 'Back to Study'],
          ]) {
            await page.goto(`${origin}/WSP%20Interview%20Prep.html#/${route}`)
            if (search)
              await page
                .getByRole('searchbox', { name: search, exact: true })
                .fill('Synthetic no-match query')
            const button = page
              .getByRole('button', { name, exact: true })
              .filter({ visible: true })
              .first()
            await button.waitFor()
            const box = await button.boundingBox()
            check(
              box && box.width >= 44 && box.height >= 44,
              `${width}/${theme}/${route}: ${name} target ${box?.width}x${box?.height}`,
            )
            await button.focus()
            await page.keyboard.press('Tab')
            await page.keyboard.press('Shift+Tab')
            check(
              await button.evaluate((el) => {
                const style = getComputedStyle(el)
                return (
                  el.matches(':focus-visible') &&
                  ((style.outlineStyle !== 'none' && parseFloat(style.outlineWidth) > 0) ||
                    style.boxShadow !== 'none')
                )
              }),
              `${width}/${theme}/${route}: ${name} missing keyboard-visible focus`,
            )
            targets.push({ route, name, box })
          }
          results.push({ width, theme, targets })
        } else {
          await page.getByRole('button', { name: 'Filters', exact: true }).click()
          await page.getByRole('menuitem', { name: /Difficulty/ }).click()
          const menu = page.getByRole('menu', { name: 'Difficulty', exact: true })
          const box = await menu.boundingBox()
          check(
            box && box.x >= 0 && box.x + box.width <= width,
            `${width}/${theme}: Difficulty menu outside viewport ${JSON.stringify(box)}`,
          )
          results.push({ width, theme, submenu: box })
          await page.screenshot({ path: `${output}/submenu-${width}-${theme}.png` })
          await page.keyboard.press('Escape')
          check(!(await menu.count()), `${width}/${theme}: Escape did not close submenu`)
        }
        if (width === 390) {
          await page.goto(`${origin}/WSP%20Interview%20Prep.html#/sessions/bh-s-2`)
          const dots = page.locator('[aria-label="Coach is typing"] .wsp-typing-dot')
          await dots.first().waitFor()
          check(
            await page.evaluate(() => matchMedia('(prefers-reduced-motion: reduce)').matches),
            `${theme}: reduced motion emulation missing`,
          )
          const animations = await dots.evaluateAll((elements) =>
            elements.map((el) => ({
              name: getComputedStyle(el).animationName,
              duration: getComputedStyle(el).animationDuration,
            })),
          )
          check(
            animations.length === 3 &&
              animations.every(
                (animation) => animation.name === 'none' || animation.duration === '0s',
              ),
            `${theme}: Study dots animate under reduced motion: ${JSON.stringify(animations)}`,
          )
          results.push({ width, theme, animations })
          await page.screenshot({ path: `${output}/study-reduced-motion-${theme}.png` })
        }
      } finally {
        release()
        await context.close()
      }
    }
} finally {
  await browser.close()
  await writeFile(`${output}/results.json`, JSON.stringify({ results, failures }, null, 2))
}
assert.deepEqual(failures, [], 'UI accessibility regressions')
console.log(
  'PASS: 320/390/430 search-clear, Home level info and Mock Back targets/focus; 720/844/1024 filter containment; reduced-motion Study status, both themes.',
)
