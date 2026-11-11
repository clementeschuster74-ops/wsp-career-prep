// Isolated, local-only color checks. No provider requests or user browser storage.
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
const output = 'output/dark-text'
await mkdir(output, { recursive: true })
const rgb = (color) =>
  color.startsWith('#')
    ? (color.length === 4
        ? color
            .slice(1)
            .split('')
            .map((v) => v + v)
            .join('')
        : color.slice(1)
      )
        .match(/../g)
        .map((v) => parseInt(v, 16))
    : color
        .match(/[\d.]+/g)
        .slice(0, 3)
        .map((v) => Number(v) * (color.startsWith('color(srgb') ? 255 : 1))
const luminance = (color) =>
  rgb(color)
    .map((v) => v / 255)
    .map((v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4))
    .reduce((sum, v, i) => sum + v * [0.2126, 0.7152, 0.0722][i], 0)
const contrast = (a, b) =>
  (Math.max(luminance(a), luminance(b)) + 0.05) / (Math.min(luminance(a), luminance(b)) + 0.05)
const results = [],
  failures = []
const check = (condition, message) => {
  if (!condition) failures.push(message)
}
const browser = await chromium.launch({ headless: true })
try {
  for (const width of [1440, 390])
    for (const theme of ['dark', 'light']) {
      const context = await browser.newContext({
        viewport: { width, height: width === 390 ? 844 : 900 },
        reducedMotion: 'reduce',
      })
      await context.addInitScript((theme) => {
        localStorage.setItem('theme', theme)
        sessionStorage.setItem('welcomed', '1')
      }, theme)
      await context.addInitScript(() => {
        const fetchOriginal = window.fetch.bind(window)
        window.fetch = async (input, options) => {
          const url = new URL(input instanceof Request ? input.url : input, location.href)
          if (url.pathname !== '/coach-api/coach' || options?.method !== 'POST')
            return fetchOriginal(input, options)
          const request = JSON.parse(options.body)
          return new Response(
            [
              {
                type: 'start',
                requestId: request.requestId,
                messageId: 'synthetic-color-response',
              },
              {
                type: 'delta',
                text: 'Synthetic contrast check: start with the cash flows, then discount them to today.',
              },
              { type: 'done', finishReason: 'complete' },
            ]
              .map((event) => JSON.stringify(event) + '\n')
              .join(''),
            { headers: { 'Content-Type': 'application/x-ndjson' } },
          )
        }
      })
      await context.route('**/*', (route) => {
        const request = route.request()
        return new URL(request.url()).origin !== origin ||
          !['GET', 'HEAD'].includes(request.method())
          ? route.abort()
          : route.continue()
      })
      const page = await context.newPage()
      page.on('pageerror', (error) => failures.push(`${width}/${theme}: ${error.message}`))
      for (const route of [
        'sessions',
        'coach',
        'mock-interviews',
        'questions',
        'questions/ACC-1?drill=1',
        'paper-lbo',
        'home',
        'books',
        'applications',
        'resume-builder',
        'networking',
      ]) {
        const label = `${route.replace(/[^a-z0-9]/gi, '-')}-${width}-${theme}`
        await page.goto(`${origin}/WSP%20Interview%20Prep.html#/${route}`)
        await page.locator('.app-sidebar').waitFor()
        await page.getByText('Loading…', { exact: true }).waitFor({ state: 'hidden' })
        if (route === 'questions')
          await page.getByRole('heading', { name: 'Questions', exact: true }).waitFor()
        let content = page
        if (['coach', 'resume-builder', 'networking'].includes(route)) {
          const iframe = page.locator('iframe:not([aria-hidden="true"])').first()
          await iframe.waitFor()
          content = await (await iframe.elementHandle()).contentFrame()
          if (route === 'coach') {
            await content.locator('.coach-composer-input').first().waitFor()
            await content.waitForFunction(
              (theme) => document.querySelector('.app-shell')?.dataset.theme === theme,
              theme,
            )
            await content
              .locator('.coach-composer-input')
              .first()
              .fill('Synthetic text contrast check.')
            await content.locator('.coach-send').click()
            await content
              .locator('.coach-message[data-role="assistant"][data-status="complete"]')
              .waitFor()
          } else {
            await content.locator('#startup-status').waitFor({ state: 'hidden', timeout: 30000 })
            await content.waitForFunction(
              (theme) => document.documentElement.dataset.wspTheme === theme,
              theme,
            )
          }
        }
        await page.getByRole('heading', { name: /^Opening / }).waitFor({ state: 'hidden' })
        await page.evaluate(
          () =>
            new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve))),
        )
        const palette = await page.locator('body').evaluate((el) => {
          const s = getComputedStyle(el)
          return Object.fromEntries(
            ['page', 'card', 'row', 'sidebar', 'ink', 'muted', 'card-body', 'placeholder'].map(
              (k) => [k, s.getPropertyValue(`--color-${k}`).trim()],
            ),
          )
        })
        const expected =
          theme === 'dark'
            ? { page: '#0b1424', card: '#101c31', row: '#172741', sidebar: '#0d1729' }
            : {
                page: '#f6f8f9',
                card: '#ffffff',
                row: '#eef1f4',
                sidebar: '#ffffff',
                ink: '#1f242b',
                muted: '#58626b',
                'card-body': '#58626b',
                placeholder: '#5f6972',
              }
        for (const [key, value] of Object.entries(expected))
          check(
            JSON.stringify(rgb(palette[key])) === JSON.stringify(rgb(value)),
            `${label}: ${key} changed (${palette[key]}, expected ${value})`,
          )
        if (route === 'questions')
          for (const count of await page
            .locator('[role="tablist"][aria-label="Topic"] .tabular-nums')
            .all()) {
            check(
              (await count.evaluate((el) => getComputedStyle(el).opacity)) === '1',
              `${label}: topic counts are not faded`,
            )
          }
        const selector =
          route === 'coach'
            ? 'h1,h2,p,.coach-composer-input,.coach-message-content'
            : ['resume-builder', 'networking'].includes(route)
              ? 'h1,h2, #editor-sections label, #editor-sections input[placeholder], #crm-panel p, .crm-empty p, .resume-library-subtitle'
              : 'main h1, main h2, main p, main [class*="text-card-body"], main [class*="text-muted"], main input[placeholder]'
        const samples = await content.locator(selector).evaluateAll((elements) =>
          elements
            .filter((el) => {
              const rect = el.getBoundingClientRect(),
                s = getComputedStyle(el)
              return (
                rect.width > 2 &&
                rect.height > 2 &&
                rect.bottom > 0 &&
                rect.top < innerHeight &&
                s.visibility !== 'hidden' &&
                !el.closest(
                  '[hidden], [inert], .paper, .superdoc-page, .visually-hidden, .sr-only',
                ) &&
                (el.textContent?.trim() || el.getAttribute('placeholder'))
              )
            })
            .slice(0, 35)
            .map((el) => {
              const placeholder = el.matches('input,textarea') && !el.value
              const s = getComputedStyle(el, placeholder ? '::placeholder' : null)
              let background = 'rgb(255, 255, 255)'
              for (let node = el; node; node = node.parentElement) {
                const color = getComputedStyle(node).backgroundColor
                if (color !== 'transparent' && color !== 'rgba(0, 0, 0, 0)') {
                  background = color
                  break
                }
              }
              return {
                text: (placeholder ? el.getAttribute('placeholder') : el.textContent)
                  .trim()
                  .slice(0, 70),
                color: s.color,
                background,
                placeholder,
                heading: el.matches('h1,h2'),
                size: s.fontSize,
              }
            }),
        )
        check(samples.length > 0, `${label}: no rendered text sampled`)
        for (const sample of samples) {
          const ratio = contrast(sample.color, sample.background)
          sample.contrast = Number(ratio.toFixed(2))
          check(
            ratio >= (theme === 'dark' ? 7 : 4.5),
            `${label}: ${sample.text}: contrast ${sample.contrast} (${sample.color} on ${sample.background})`,
          )
          if (theme === 'dark')
            check(
              luminance(sample.color) >= 0.55,
              `${label}: ${sample.text}: text remains dim (${sample.color})`,
            )
        }
        if (theme === 'dark')
          check(
            contrast(palette.ink, palette.page) >= 12,
            `${label}: primary text contrast below 12`,
          )
        for (const frame of page.frames())
          check(
            await frame.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1),
            `${label}: horizontal overflow in ${frame.url()}`,
          )
        await page.screenshot({ path: `${output}/${label}.png` })
        results.push({ route, width, theme, palette, samples })
        console.log(`${label}: ${samples.length} rendered text/placeholder samples`)
      }
      await context.close()
    }
} finally {
  await browser.close()
  await writeFile(`${output}/results.json`, JSON.stringify({ results, failures }, null, 2))
}
console.log(JSON.stringify({ screens: results.length, failures }, null, 2))
assert.equal(
  failures.length,
  0,
  'Dark text is bright/readable; light palette and dark surfaces stay unchanged',
)
