// Money stays text and formulas render: a single $ never opens math in a Coach reply; $$...$$
// (inline or on its own line) and \(...\) do. Synthetic reply only, no provider request.
import assert from 'node:assert/strict'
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
const reply = [
  'If it raises $100 of debt and holds $50 of cash, equity value is unchanged.',
  'Inline: $$EV = E + D$$ and \\(1 + r\\).',
  '$$EV = E + D - C$$',
].join('\n\n')
const browser = await chromium.launch({ headless: true })
try {
  const context = await browser.newContext({ viewport: { width: 1280, height: 900 } })
  await context.route('**/*', (route) =>
    new URL(route.request().url()).origin !== origin || route.request().method() === 'POST'
      ? route.abort()
      : route.continue(),
  )
  await context.addInitScript((text) => {
    const original = window.fetch.bind(window)
    window.fetch = async (input, options) => {
      const url = new URL(input instanceof Request ? input.url : input, location.href)
      if (url.pathname !== '/coach-api/coach' || options?.method !== 'POST')
        return original(input, options)
      const { requestId } = JSON.parse(options.body)
      const events = [
        { type: 'start', requestId, messageId: 'synthetic-math' },
        { type: 'delta', text },
        { type: 'done', finishReason: 'complete' },
      ]
      return new Response(events.map((event) => JSON.stringify(event) + '\n').join(''), {
        headers: { 'Content-Type': 'application/x-ndjson' },
      })
    }
  }, reply)
  const page = await context.newPage()
  await page.goto(`${origin}/coach/?view=coach`)
  const input = page.locator('.coach-composer-input').first()
  await input.waitFor()
  await input.fill('Synthetic math check')
  await page.locator('.coach-send').click()
  const answer = page.locator('.coach-message[data-role="assistant"][data-status="complete"]')
  await answer.waitFor()
  const [money, inline, block] = await answer.locator('.coach-rich-text > *').evaluateAll((nodes) =>
    nodes.map((node) => ({
      text: node.textContent,
      inline: node.querySelectorAll('.katex:not(.katex-display .katex)').length,
      display: node.querySelectorAll('.katex-display').length + node.matches('.katex-display'),
      errors: node.querySelectorAll('.katex-error').length,
    })),
  )
  assert.equal(
    money.text,
    'If it raises $100 of debt and holds $50 of cash, equity value is unchanged.',
  )
  assert.deepEqual([money.inline, money.display, money.errors], [0, 0, 0], 'Money is plain text')
  assert.deepEqual([inline.inline, inline.errors], [2, 0], '$$...$$ and \\(...\\) render inline')
  assert.deepEqual([block.display, block.errors], [1, 0], 'A $$...$$ line renders as a block')
  console.log('PASS: $100 and $50 stay text; $$EV = E + D$$ renders inline and as a block')
} finally {
  await browser.close()
}
