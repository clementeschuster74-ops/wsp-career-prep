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
await mkdir('output/coach-stream', { recursive: true })
const browser = await chromium.launch({ headless: true })
try {
  for (const width of [1440, 390])
    for (const theme of ['light', 'dark']) {
      const context = await browser.newContext({ viewport: { width, height: 900 } })
      await context.route('**/*', (route) =>
        new URL(route.request().url()).origin !== origin || route.request().method() === 'POST'
          ? route.abort()
          : route.continue(),
      )
      await context.addInitScript(() => {
        const fetchOriginal = window.fetch.bind(window)
        window.__streamTest = { ready: false, aborted: false }
        window.fetch = async (input, options) => {
          const url = new URL(input instanceof Request ? input.url : input, location.href)
          if (url.pathname !== '/coach-api/coach' || options?.method !== 'POST')
            return fetchOriginal(input, options)
          const request = JSON.parse(options.body)
          const encoder = new TextEncoder()
          const body = new ReadableStream({
            start(controller) {
              const push = (event) =>
                controller.enqueue(encoder.encode(JSON.stringify(event) + '\n'))
              window.__streamTest.push = push
              window.__streamTest.finish = () => {
                push({ type: 'done', finishReason: 'complete' })
                controller.close()
              }
              options.signal?.addEventListener(
                'abort',
                () => {
                  window.__streamTest.aborted = true
                  controller.error(new DOMException('Synthetic request stopped', 'AbortError'))
                },
                { once: true },
              )
              push({
                type: 'start',
                requestId: request.requestId,
                messageId: 'synthetic-stream-response',
              })
              window.__streamTest.ready = true
            },
          })
          return new Response(body, { headers: { 'Content-Type': 'application/x-ndjson' } })
        }
      })
      const page = await context.newPage()
      await page.goto(`${origin}/coach/?view=coach`)
      const input = page.locator('.coach-composer-input').first()
      await input.waitFor()
      await page.evaluate(
        (theme) => window.postMessage({ type: 'wsp-theme', theme }, location.origin),
        theme,
      )
      await page.waitForFunction(
        (theme) => document.querySelector('.app-shell').dataset.theme === theme,
        theme,
      )
      await input.fill('Explain the steps in this synthetic example.')
      const composerTop = () =>
        page
          .locator('.coach-composer')
          .first()
          .evaluate((element) => Math.round(element.getBoundingClientRect().top))
      // "Coach is responding." shows just above the input bar, alone, without moving it.
      const responding = () =>
        page.locator('.coach-working-status').evaluate((element) => {
          const box = element.getBoundingClientRect()
          const composer = document.querySelector('.coach-composer').getBoundingClientRect()
          return (
            element.textContent.includes('Coach is responding') &&
            getComputedStyle(element).opacity === '1' &&
            box.bottom <= composer.top
          )
        })
      await page.locator('.coach-send').click()
      await page.waitForFunction(() => window.__streamTest.ready)
      await page.locator('.coach-stop').waitFor()
      assert.ok(await responding(), '"Coach is responding." shows above the input bar')
      assert.deepEqual(
        await page
          .locator('.coach-working-status')
          .evaluate((element) =>
            [...element.children].map((child) => getComputedStyle(child).animationName),
          ),
        ['coach-working-spin', 'coach-working-shimmer'],
        'It has the spinner and the silver shine',
      )
      await page.evaluate(() =>
        window.__streamTest.push({ type: 'delta', text: 'Start with the cash flows. ' }),
      )
      const answer = page.locator('.coach-message[data-role="assistant"]').last()
      await answer.getByText('Start with the cash flows.', { exact: false }).waitFor()
      assert.equal(
        await answer.getAttribute('data-status'),
        'streaming',
        'Text is visible before completion',
      )
      assert.ok(await responding(), 'It stays above the input bar as the answer is written')
      const arrival = await answer
        .locator('.coach-rich-text > p')
        .first()
        .evaluate((element) => {
          const animation = element.getAnimations()[0]
          return animation
            ? {
                opacity: Number(animation.effect.getKeyframes()[0].opacity),
                duration: animation.effect.getTiming().duration,
              }
            : null
        })
      if (arrival) {
        assert.ok(arrival.opacity >= 0.8, 'New text is readable immediately')
        assert.ok(arrival.duration <= 180, 'Text reveal is brief')
      }
      assert.equal(
        await answer.getByRole('button', { name: 'Copy response', exact: true }).count(),
        0,
        'Response actions wait until completion',
      )
      await page.evaluate(() =>
        window.__streamTest.push({
          type: 'delta',
          text: 'Then discount them.\n\n## Work through the steps\n\n1. Forecast the cash flows.\n2. Apply the discount rate.\n\n',
        }),
      )
      await answer.getByRole('heading', { name: 'Work through the steps', exact: true }).waitFor()
      assert.equal(await answer.locator('li').count(), 2, 'Incoming lists are formatted')
      await page.waitForTimeout(180)
      await page.screenshot({ path: `output/coach-stream/progressive-${width}-${theme}.png` })
      await page.emulateMedia({ reducedMotion: 'reduce' })
      assert.equal(
        await answer
          .locator('.coach-rich-text > p')
          .first()
          .evaluate((element) => getComputedStyle(element).animationName),
        'none',
      )
      await page.evaluate(() =>
        window.__streamTest.push({
          type: 'delta',
          text: 'A later explanation with more detail.\n\n'.repeat(35),
        }),
      )
      const scrollRoot = page.locator('[data-coach-scroll-root="true"]').first()
      await page.waitForFunction(() => {
        const root = document.querySelector('[data-coach-scroll-root="true"]')
        return root && root.scrollHeight > root.clientHeight + 200
      })
      await scrollRoot.evaluate((element) => {
        element.scrollTop = element.scrollHeight
      })
      const scrollBox = await scrollRoot.boundingBox()
      await page.mouse.move(scrollBox.x + scrollBox.width / 2, scrollBox.y + scrollBox.height / 2)
      await page.mouse.wheel(0, -300)
      await page.waitForTimeout(150)
      const readerPosition = await scrollRoot.evaluate((element) => element.scrollTop)
      assert.ok(readerPosition > 0, 'Reader has deliberately scrolled inside the transcript')
      assert.ok(
        await scrollRoot.evaluate(
          (element) => element.scrollHeight - element.clientHeight - element.scrollTop > 32,
        ),
        'Reader is away from the latest text',
      )
      await page.evaluate(() =>
        window.__streamTest.push({
          type: 'delta',
          text: '\n\nAdditional text should not move the reader.',
        }),
      )
      await answer
        .getByText('Additional text should not move the reader.', { exact: true })
        .waitFor()
      assert.ok(
        Math.abs((await scrollRoot.evaluate((element) => element.scrollTop)) - readerPosition) < 2,
        'Streaming preserves the reader scroll position',
      )
      // The dots move to Jump to latest, which leads to the answer as it's written and then lets go.
      const jump = page.locator('.coach-jump-latest')
      assert.equal(
        await jump.evaluate((element) => getComputedStyle(element, '::before').content),
        '""',
        'Jump to latest shows the dots while the Coach answers',
      )
      assert.equal(
        await page
          .locator('.coach-working-status')
          .evaluate((element) => getComputedStyle(element).opacity),
        '0',
        'Only one of the two shows at a time',
      )
      await jump.click()
      await jump.waitFor({ state: 'detached' })
      await page.evaluate(() =>
        window.__streamTest.push({
          type: 'delta',
          text: '\n\nA following explanation.\n\n'.repeat(10),
        }),
      )
      await answer.getByText('A following explanation.').last().waitFor()
      await page.waitForFunction(() => {
        const root = document.querySelector('[data-coach-scroll-root="true"]')
        return root.scrollHeight - root.clientHeight - root.scrollTop <= 32
      })
      const restingTop = await composerTop()
      await page.evaluate(() => window.__streamTest.finish())
      await page.locator('.coach-message[data-role="assistant"][data-status="complete"]').waitFor()
      assert.ok(
        Math.abs((await composerTop()) - restingTop) < 2,
        'The input bar stays put when the answer ends',
      )
      await answer.getByRole('button', { name: 'Copy response', exact: true }).waitFor()
      assert.ok(
        (await answer.innerText()).includes('Start with the cash flows. Then discount them.'),
      )
      // Regenerate replaces the answer in place; earlier versions stay behind the version arrows.
      const assistants = page.locator('.coach-message[data-role="assistant"]')
      for (const version of [2, 3]) {
        await page.evaluate(() => {
          window.__streamTest.ready = false
        })
        await answer.getByRole('button', { name: 'Regenerate response', exact: true }).click()
        await page.waitForFunction(() => window.__streamTest.ready)
        await page.evaluate(
          (version) =>
            window.__streamTest.push({ type: 'delta', text: `Regenerated answer ${version}.` }),
          version,
        )
        await page.getByText(`Regenerated answer ${version}.`, { exact: true }).waitFor()
        assert.equal(
          await assistants.count(),
          1,
          'Regenerating shows one answer, never the old one beside it',
        )
        await page.evaluate(() => window.__streamTest.finish())
        await answer
          .locator('.coach-response-versions')
          .getByText(`${version} of ${version}`)
          .waitFor()
      }
      await answer.getByRole('button', { name: 'Previous response version', exact: true }).click()
      await answer.getByText('Regenerated answer 2.', { exact: true }).waitFor()
      await input.fill('Keep this unsent draft.')
      await page.locator('.coach-send').click()
      await page.locator('.coach-stop').waitFor()
      await page.evaluate(() =>
        window.__streamTest.push({ type: 'delta', text: 'This partial response is retained.' }),
      )
      await page.getByText('This partial response is retained.', { exact: true }).waitFor()
      await page.locator('.coach-stop').click()
      assert.equal(await page.evaluate(() => window.__streamTest.aborted), true)
      assert.ok(
        await page.getByText('This partial response is retained.', { exact: true }).isVisible(),
      )
      assert.equal(
        await page.evaluate(() => document.documentElement.scrollWidth > innerWidth),
        false,
      )
      await page.emulateMedia({ reducedMotion: 'reduce' })
      console.log(
        `PASS ${width}px ${theme}: "Coach is responding." (spinner, shine) above a still input bar, readable incremental text, headings/list, stable reading position, Jump to latest follows, reduced motion, completion actions, in-place Regenerate with versions, Stop/partial retention; synthetic stream only`,
      )
      await context.close()
    }
} finally {
  await browser.close()
}
