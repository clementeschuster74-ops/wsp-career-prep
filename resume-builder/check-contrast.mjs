import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
const origin = process.env.WSP_WORKSPACE_ORIGIN
if (origin && !['localhost', '127.0.0.1', '[::1]'].includes(URL.parse(origin)?.hostname)) {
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
const css = (
  await Promise.all(
    ['app/styles.css', 'app/docs-workspace.css', 'embedded.css'].map((file) =>
      readFile(new URL(file, import.meta.url), 'utf8'),
    ),
  )
).join('\n')
const browser = await chromium.launch({ headless: true })
try {
  const page = await browser.newPage()
  await page.setContent(
    `<style>${css}</style><article class="coach-message user"><p>A readable Coach message</p></article><article class="docs-message is-user"><p>A readable document Coach message</p></article><div class="paper-stage"><div class="paper">Resume text</div></div><div class="docs-document"><div id="docs-host"><div class="superdoc-page">Native document text</div></div></div>`,
  )
  for (const theme of ['light', 'dark']) {
    for (const width of [390, 1440]) {
      await page.setViewportSize({ width, height: 900 })
      await page.evaluate((theme) => {
        document.documentElement.dataset.wspTheme = theme
      }, theme)
      const colors = await page.evaluate(() => {
        const luminance = (color) =>
          color
            .match(/[\d.]+/g)
            .slice(0, 3)
            .map(Number)
            .map((value) => {
              const n = value / 255
              return n <= 0.04045 ? n / 12.92 : ((n + 0.055) / 1.055) ** 2.4
            })
            .reduce((sum, n, i) => sum + n * [0.2126, 0.7152, 0.0722][i], 0)
        const contrast = (a, b) =>
          (Math.max(luminance(a), luminance(b)) + 0.05) /
          (Math.min(luminance(a), luminance(b)) + 0.05)
        const style = (selector) => getComputedStyle(document.querySelector(selector))
        return {
          messages: ['.coach-message.user', '.docs-message.is-user'].map((selector) =>
            contrast(style(selector).color, style(selector).backgroundColor),
          ),
          papers: ['.paper', '.superdoc-page'].map((selector) => style(selector).backgroundColor),
          canvas: ['.paper-stage', '.docs-document'].map((selector) =>
            contrast('rgb(255, 255, 255)', style(selector).backgroundColor),
          ),
        }
      })
      assert.ok(
        colors.messages.every((value) => value >= 4.5),
        `${theme}/${width}: message contrast ${colors.messages}`,
      )
      assert.deepEqual(colors.papers, ['rgb(255, 255, 255)', 'rgb(255, 255, 255)'])
      assert.ok(
        colors.canvas.every((value) => value >= 1.2),
        `${theme}/${width}: paper canvas must be distinct`,
      )
      console.log(
        `PASS ${theme}/${width}: message contrast ${colors.messages.map((n) => n.toFixed(1)).join(', ')}:1; white paper on distinct canvas.`,
      )
    }
  }
  if (origin) {
    // Isolated synthetic history exercises the real UI without provider calls or user storage.
    const context = await browser.newContext({ viewport: { width: 1440, height: 1000 } })
    const app = await context.newPage()
    await app.goto(`${origin}/resume-builder/?theme=dark`)
    await app.locator('#startup-status').waitFor({ state: 'hidden', timeout: 30000 })
    await app.waitForFunction(() => localStorage.getItem('ai-resume-builder:team-demo:v1') !== null)
    await app.evaluate(() => {
      const store = JSON.parse(localStorage.getItem('ai-resume-builder:team-demo:v1'))
      for (const resume of store.resumes)
        localStorage.setItem(
          `wsp-resume-coach:v2:${resume.id}`,
          JSON.stringify({
            version: 2,
            activeId: 'contrast-check',
            chats: [
              {
                id: 'contrast-check',
                draft: 'Unsent draft remains here.',
                messages: [
                  {
                    role: 'user',
                    content: 'Please help improve this resume bullet without changing the facts.',
                  },
                  {
                    role: 'assistant',
                    content:
                      'Select the bullet you would like to improve. Your resume remains unchanged.',
                  },
                ],
              },
            ],
          }),
        )
    })
    await app.reload()
    await app.locator('#startup-status').waitFor({ state: 'hidden' })
    await app.locator('[data-library-open]').first().click()
    await app.locator('#tab-ai').click()
    for (const theme of ['dark', 'light']) {
      await app.evaluate((theme) => {
        document.documentElement.dataset.wspTheme = theme
      }, theme)
      // One evaluate: Coach re-renders the transcript once its lazy rich-text bundle arrives, which can
      // detach an element between a locator's lookup and its evaluate.
      await app.locator('.coach-message.user').waitFor()
      const message = await app.evaluate(() => {
        const element = document.querySelector('.coach-message.user')
        const token = (name) => {
          const probe = document.body.appendChild(document.createElement('i'))
          probe.style.color = `var(${name})`
          const value = getComputedStyle(probe).color
          probe.remove()
          return value
        }
        return {
          text: element.textContent,
          ink: getComputedStyle(element).color,
          background: getComputedStyle(element).backgroundColor,
          row: token('--color-row'),
          tab: token('--color-tab'),
          foreground: token('--color-foreground'),
        }
      })
      assert.ok(message.text.includes('Please help improve'))
      // The student's bubble is Row Tint (Tab in dark, where Row Tint barely parts from the panel) in
      // Ink, from src/index.css (embedded.css mirrors them; check-design-tokens.mjs).
      assert.equal(message.background, theme === 'dark' ? message.tab : message.row)
      assert.equal(message.ink, message.foreground)
      assert.equal(await app.locator('#coach-input').inputValue(), 'Unsent draft remains here.')
      await app.screenshot({ path: `/tmp/wsp-contrast-${theme}.png` })
    }
    console.log(
      'PASS: actual Coach history and unsent draft retained in both themes; screenshots captured.',
    )
    await context.close()
  }
} finally {
  await browser.close()
}
