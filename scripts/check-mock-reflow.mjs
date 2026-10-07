// Local isolated layout/interaction check; no provider, microphone, or saved user data.
import assert from 'node:assert/strict'
import { mkdir, readFile, writeFile } from 'node:fs/promises'
import { homedir } from 'node:os'
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
const origin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18898'
assert(['localhost', '127.0.0.1'].includes(new URL(origin).hostname))
const { chromium } = await import(
  pathToFileURL(
    resolve(
      process.env.WSP_RESUME_SOURCE || resolve(homedir(), 'Desktop/render-deploy-wsp'),
      'node_modules/playwright/index.mjs',
    ),
  )
)
const experimental = process.env.WSP_MOCK_REFLOW_CSS
  ? await readFile(process.env.WSP_MOCK_REFLOW_CSS, 'utf8')
  : null
const output = 'output/mock-reflow'
await mkdir(output, { recursive: true })
const browser = await chromium.launch({ headless: true }),
  results = []
async function settle(page) {
  await page.evaluate(
    () => new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r))),
  )
}
async function reachable(locator, page) {
  await locator.scrollIntoViewIfNeeded()
  const box = await locator.boundingBox()
  assert(box && box.height >= 44, 'Touch action keeps a 44px height')
  assert(
    box.y >= 0 && box.y + box.height <= page.viewportSize().height + 1,
    'Action can be scrolled fully into view',
  )
  assert(
    await locator.evaluate((e) => {
      const b = e.getBoundingClientRect(),
        hit = document.elementFromPoint(b.x + b.width / 2, b.y + b.height / 2)
      return hit === e || e.contains(hit)
    }),
    'Action is not covered by another layer',
  )
  assert(
    await locator.evaluate((e) => {
      const b = e.getBoundingClientRect()
      for (let p = e.parentElement; p; p = p.parentElement) {
        if (!['auto', 'scroll', 'hidden'].includes(getComputedStyle(p).overflowY)) continue
        const r = p.getBoundingClientRect(),
          top = r.top + p.clientTop
        if (b.top < top - 1 || b.bottom > top + p.clientHeight + 1) return false
      }
      return true
    }),
    'Complete action fits its clipping/scroll ancestors',
  )
}
try {
  for (const [width, height] of process.env.WSP_REFLOW_BOUNDARY
    ? [
        [320, 601],
        [320, 650],
        [320, 700],
        [320, 844],
      ]
    : [
        [320, 844],
        [390, 844],
        [430, 932],
        [844, 390],
        [720, 450],
        [1440, 900],
      ])
    for (const theme of ['light', 'dark']) {
      const context = await browser.newContext({
        viewport: { width, height },
        reducedMotion: 'reduce',
      })
      await context.addInitScript(
        ({ theme, boundary }) => {
          localStorage.setItem('theme', theme)
          if (boundary) localStorage.setItem('role', 'Hedge Fund / Equity Research')
        },
        { theme, boundary: !!process.env.WSP_REFLOW_BOUNDARY },
      )
      const blocked = []
      await context.route('**/*', (r) => {
        const request = r.request()
        if (
          new URL(request.url()).origin !== origin ||
          !['GET', 'HEAD'].includes(request.method())
        ) {
          blocked.push(request.method())
          return r.abort()
        }
        return r.continue()
      })
      const page = await context.newPage(),
        label = `${width}x${height}-${theme}`
      await page.goto(`${origin}/WSP%20Interview%20Prep.html#/mock-interviews/new`)
      const input = page.getByRole('textbox', { name: 'Message the coordinator' })
      await input.waitFor()
      if (experimental) await page.addStyleTag({ content: experimental })
      await settle(page)
      const transcript = page.locator('.mock-setup .mock-transcript')
      const geometry = await transcript.evaluate((e) => ({
        top: e.scrollTop,
        height: e.clientHeight,
        scrollHeight: e.scrollHeight,
        overflow: getComputedStyle(e).overflowY,
      }))
      assert.equal(
        geometry.top,
        0,
        `${label}: initial introduction must not start midway through its text`,
      )
      assert(
        geometry.scrollHeight <= geometry.height + 1,
        `${label}: full initial introduction fits its own region`,
      )
      const send = page.getByRole('button', { name: 'Send', exact: true })
      if (height >= 844) {
        const b = await send.boundingBox()
        assert(
          b.y + b.height <= height,
          `${label}: initial composer controls fit without outer-stage scrolling`,
        )
      }
      await page.screenshot({ path: `${output}/${label}.png` })
      const options = page
        .getByRole('dialog', { name: 'What kind of interview would you like to run?' })
        .getByRole('button')
        .filter({
          hasText: /Full Interview|Technical-Heavy|Behavioral-Heavy|Focus on Specific Topics/,
        })
      assert.equal(await options.count(), 4)
      for (const option of await options.all()) await reachable(option, page)
      await options.first().focus()
      for (let step = 0; step < 3; step++) await page.keyboard.press('ArrowDown')
      assert(
        await options.last().evaluate((e) => e === document.activeElement),
        'Keyboard reaches the final setup choice',
      )
      await reachable(options.last(), page)
      await input.fill('Synthetic unsent setup draft')
      await page
        .getByRole('navigation', { name: 'AI Coach modes' })
        .getByRole('button', { name: 'Study', exact: true })
        .click()
      await page
        .getByRole('navigation', { name: 'AI Coach modes' })
        .getByRole('button', { name: 'Mock Interview', exact: true })
        .click()
      assert.equal(
        await input.inputValue(),
        'Synthetic unsent setup draft',
        'Mode switch preserves draft',
      )
      if (width <= 430) {
        await page.setViewportSize({ width, height: 420 })
        await settle(page)
        await input.focus()
        await reachable(send, page)
        assert.equal(
          await input.inputValue(),
          'Synthetic unsent setup draft',
          'Keyboard-height reflow preserves draft',
        )
        await page.setViewportSize({ width, height })
        await settle(page)
      }
      if (width === 320 && height === 844) {
        await options.filter({ hasText: 'Full Interview' }).click()
        const difficulty = page.getByRole('dialog', { name: 'How challenging should I make it?' })
        await difficulty.waitFor()
        for (const option of await difficulty
          .getByRole('button')
          .filter({ hasText: /Adaptive|Standard|Advanced/ })
          .all()) {
          await reachable(option, page)
        }
        await difficulty.getByRole('button', { name: 'Skip', exact: true }).click()
        const review = page.getByRole('dialog', { name: 'Ready to begin?' })
        await review.waitFor()
        await settle(page)
        const laterGeometry = await transcript.evaluate((e) => ({
          height: e.clientHeight,
          scrollHeight: e.scrollHeight,
          top: e.scrollTop,
        }))
        assert(
          laterGeometry.scrollHeight > laterGeometry.height,
          'Later conversation retains its own scroll area',
        )
        assert(laterGeometry.top > 0, 'Later conversation follows the latest coordinator prompt')
        await reachable(review.getByRole('button', { name: /Start interview/ }), page)
        await reachable(review.getByRole('button', { name: /Adjust setup/ }), page)
        await reachable(send, page)
        assert.equal(
          await input.inputValue(),
          'Synthetic unsent setup draft',
          'Setup choices preserve the unsent draft',
        )
        await page.screenshot({ path: `${output}/${label}-review.png` })
      }
      await page.getByRole('button', { name: 'Back to Mock Interviews' }).scrollIntoViewIfNeeded()
      assert.equal(
        await page.evaluate(() => document.documentElement.scrollWidth > innerWidth),
        false,
      )
      assert.deepEqual(
        blocked.filter((method) => method !== 'GET' && method !== 'HEAD'),
        [],
        'No provider or mutation requests',
      )
      results.push({ label, geometry, experimental: !!experimental })
      await context.close()
      console.log('PASS', label)
    }
} finally {
  await browser.close()
  await writeFile(
    `${output}/results${process.env.WSP_REFLOW_BOUNDARY ? '-boundary' : ''}${experimental ? '-experiment' : ''}.json`,
    JSON.stringify(results, null, 2),
  )
}
