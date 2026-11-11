// Local-only UI checks use isolated storage and never submit provider requests.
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

const { chromium } = await import(
  pathToFileURL(
    resolve(
      process.env.WSP_RESUME_SOURCE || resolve(import.meta.dirname, '../.workspace-runtime/resume'),
      'node_modules/playwright/index.mjs',
    ),
  )
)
const output = resolve('output/mobile')
await mkdir(output, { recursive: true })
const browser = await chromium.launch({ headless: true })
const results = [],
  failures = []
const viewports = process.env.MOBILE_QUICK
  ? [{ width: 320, height: 844 }]
  : [
      { width: 320, height: 844 },
      { width: 390, height: 844 },
      { width: 430, height: 932 },
      { width: 844, height: 390 },
      { width: 390, height: 420 },
      { width: 768, height: 1024 },
      { width: 1440, height: 900 },
    ]
const routes = [
  'questions',
  'questions/ACC-1?drill=1',
  'paper-lbo',
  'coach',
  'mock-interviews/new',
  'sessions',
  'sessions/bh-s-2',
  'home',
  'resume-builder',
  'networking',
  'applications',
  'books',
]
try {
  for (const viewport of viewports)
    for (const theme of ['dark', 'light']) {
      const context = await browser.newContext({ viewport, reducedMotion: 'reduce' })
      await context.addInitScript((theme) => {
        localStorage.setItem('theme', theme)
        localStorage.setItem('drill-mode', 'chat')
        sessionStorage.setItem('welcomed', '1')
      }, theme)
      await context.route('**/*', (route) =>
        route.request().method() === 'POST'
          ? route.fulfill({
              status: 503,
              json: { error: { message: 'Provider disabled during layout verification' } },
            })
          : route.continue(),
      )
      const page = await context.newPage()
      page.on('pageerror', (error) => failures.push(`${viewport.width}/${theme}: ${error.message}`))
      for (const route of routes) {
        await page.goto(`${origin}/WSP%20Interview%20Prep.html#/${route}`)
        await page.locator('.app-sidebar').waitFor()
        await page.getByText('Loading…', { exact: true }).waitFor({ state: 'hidden' })
        if (['coach', 'resume-builder', 'networking'].includes(route))
          await page.locator('iframe').waitFor()
        for (const frame of page.frames().slice(1)) {
          if (frame.url().includes('/resume-builder/'))
            await frame.locator('#startup-status').waitFor({ state: 'hidden', timeout: 30000 })
          if (frame.url().includes('/coach/'))
            await frame.locator('.app-shell[data-app-ready="true"]').waitFor({ timeout: 30000 })
        }
        if (route === 'paper-lbo') await page.locator('.paper-lbo').waitFor()
        if (route === 'coach')
          await page.frameLocator('iframe').locator('.coach-composer-input').first().waitFor()
        await page.getByRole('heading', { name: /^Opening / }).waitFor({ state: 'hidden' })
        if (viewport.width <= 900) {
          const main = await page.locator('main').boundingBox()
          assert.equal(main.x, 0, 'Mobile workspace uses full width, without a sidebar rail')
          if (route === 'resume-builder') {
            const box = await page.locator('iframe').boundingBox()
            assert.ok(
              box.y >= 52 && box.y + box.height <= viewport.height + 1,
              'Editor fits below mobile navigation',
            )
          }
        }
        await page.evaluate(() => document.fonts.ready)
        const surfaces = []
        for (const frame of page.frames()) {
          const sizes = await frame.evaluate(() => ({
            width: innerWidth,
            scrollWidth: document.documentElement.scrollWidth,
            overflow: [...document.querySelectorAll('body *')]
              .filter(
                (e) =>
                  e.getClientRects().length &&
                  !e.closest('[hidden], [inert], .paper, .superdoc-page'),
              )
              .filter((e) => e.getBoundingClientRect().right > innerWidth + 2)
              .slice(0, 8)
              .map((e) => ({ tag: e.tagName, id: e.id, cls: String(e.className).slice(0, 90) })),
          }))
          surfaces.push({ url: frame.url(), ...sizes })
          if (sizes.scrollWidth > sizes.width + 1)
            failures.push(
              `${viewport.width}x${viewport.height}/${theme}/${route}: ${sizes.scrollWidth} > ${sizes.width} in ${frame.url()} ${JSON.stringify(sizes.overflow)}`,
            )
        }
        results.push({ viewport, theme, route, surfaces })
        await page.screenshot({
          path: resolve(
            output,
            `${route.replace(/[^a-z0-9]/gi, '-')}-${viewport.width}x${viewport.height}-${theme}.png`,
          ),
        })
      }
      if (viewport.width <= 900) {
        await page.getByRole('button', { name: 'Menu', exact: true }).click()
        const menu = page.getByRole('dialog', { name: 'Navigation', exact: true })
        assert.deepEqual(
          await menu.boundingBox(),
          { x: 0, y: 0, ...viewport },
          'Navigation covers the entire app',
        )
        assert.equal(await page.locator('main').evaluate((e) => e.inert), true)
        await page.screenshot({
          path: resolve(output, `navigation-${viewport.width}x${viewport.height}-${theme}.png`),
        })
        await page.keyboard.press('Escape')
        assert.equal(
          await page
            .getByRole('button', { name: 'Menu', exact: true })
            .evaluate((e) => e === document.activeElement),
          true,
        )
      }
      await context.close()
    }
} finally {
  await browser.close()
  await writeFile(resolve(output, 'results.json'), JSON.stringify({ results, failures }, null, 2))
}
console.log(JSON.stringify({ screens: results.length, failures }, null, 2))
assert.equal(failures.length, 0, 'Mobile layouts must fit their viewport')
