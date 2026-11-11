// Isolated local presentation check; synthetic reply, no provider or microphone.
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
await mkdir('output/ui-zones', { recursive: true })
const browser = await chromium.launch()
try {
  for (const width of [320, 390, 430, 1440])
    for (const theme of ['light', 'dark']) {
      const c = await browser.newContext({
        viewport: { width, height: 900 },
        reducedMotion: 'reduce',
      })
      await c.addInitScript((theme) => {
        localStorage.setItem('theme', theme)
        const fetchOriginal = window.fetch.bind(window)
        window.fetch = async (input, options) => {
          const url = new URL(input instanceof Request ? input.url : input, location.href)
          if (url.pathname != '/coach-api/coach' || options?.method !== 'POST')
            return fetchOriginal(input, options)
          const request = JSON.parse(options.body)
          return new Response(
            [
              { type: 'start', requestId: request.requestId, messageId: 'region-check' },
              {
                type: 'delta',
                text: 'Let’s work through this together. Which topic would you like to practice?',
              },
              { type: 'done', finishReason: 'complete' },
            ]
              .map((e) => JSON.stringify(e) + '\n')
              .join(''),
            { headers: { 'Content-Type': 'application/x-ndjson' } },
          )
        }
      }, theme)
      await c.route('**/*', (r) =>
        new URL(r.request().url()).origin !== origin || r.request().method() === 'POST'
          ? r.abort()
          : r.continue(),
      )
      const p = await c.newPage()
      await p.goto(`${origin}/WSP%20Interview%20Prep.html#/ask`)
      const iframe = p.locator('iframe[title="Coach workspace"][aria-hidden="false"]')
      await iframe.waitFor()
      const f = await (await iframe.elementHandle()).contentFrame()
      await f.locator('.coach-composer-input').fill('Help me practice.')
      await f.locator('.coach-send').click()
      await f.locator('.coach-message[data-role="assistant"][data-status="complete"]').waitFor()
      const geometry = await f.evaluate(() =>
        Object.fromEntries(
          [
            '.coach-control-rail',
            '.coach-view-workspace',
            '.coach-session',
            '.coach-transcript',
            '.coach-conversation-timestamp',
            '.coach-composer-dock',
          ].map((s) => {
            const e = document.querySelector(s),
              r = e.getBoundingClientRect(),
              c = getComputedStyle(e)
            return [
              s,
              {
                top: r.top,
                bottom: r.bottom,
                height: r.height,
                scrollTop: e.scrollTop,
                scrollHeight: e.scrollHeight,
                position: c.position,
                margin: c.margin,
                padding: c.padding,
                gridRow: c.gridRow,
              },
            ]
          }),
        ),
      )
      await p.screenshot({ path: `output/ui-zones/actual-${width}-${theme}.png` })
      if (width <= 700)
        assert.ok(
          geometry['.coach-conversation-timestamp'].top >= geometry['.coach-control-rail'].bottom,
          'Date stays fully below the mobile tools bar',
        )
      assert.ok(
        await f.locator('.coach-conversation-timestamp').evaluate((e) => {
          const r = e.getBoundingClientRect(),
            hit = document.elementFromPoint(r.x + r.width / 2, r.y + r.height / 2)
          return hit === e || e.contains(hit)
        }),
        'Date is visible, not covered by a toolbar',
      )
      assert.equal(await f.evaluate(() => document.documentElement.scrollWidth > innerWidth), false)
      await f.locator('.coach-composer-input').fill('Retain this draft.')
      await p.evaluate(() => {
        location.hash = '#/coach'
      })
      await p.evaluate(() => {
        location.hash = '#/ask'
      })
      assert.equal(await f.locator('.coach-composer-input').inputValue(), 'Retain this draft.')
      console.log(`PASS ${width}/${theme}: visible date, contained layout, retained draft`)
      await c.close()
    }
} finally {
  await browser.close()
}
