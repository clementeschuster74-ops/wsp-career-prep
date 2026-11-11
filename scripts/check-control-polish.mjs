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
const output = 'output/playwright'
await mkdir(output, { recursive: true })
const appearance = (locator) =>
  locator.evaluate((el) => {
    const style = getComputedStyle(el),
      tick = getComputedStyle(el, '::after')
    const canvas = document.createElement('canvas')
    canvas.width = canvas.height = 1
    const ctx = canvas.getContext('2d')
    const rgba = (color) => {
      ctx.clearRect(0, 0, 1, 1)
      ctx.fillStyle = color
      ctx.fillRect(0, 0, 1, 1)
      return [...ctx.getImageData(0, 0, 1, 1).data]
    }
    const luminance = (rgb) =>
      rgb
        .slice(0, 3)
        .map((v) => {
          v /= 255
          return v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4
        })
        .reduce((sum, v, i) => sum + v * [0.2126, 0.7152, 0.0722][i], 0)
    const background = rgba(style.backgroundColor),
      ink = rgba(el.type === 'checkbox' ? tick.borderBottomColor : style.color)
    const a = luminance(background),
      b = luminance(ink)
    return {
      alpha: background[3],
      background: style.backgroundColor,
      contrast: (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05),
      width: el.getBoundingClientRect().width,
      height: el.getBoundingClientRect().height,
      radius: style.borderRadius,
      outline: style.outlineStyle,
      outlineWidth: style.outlineWidth,
      appearance: style.appearance,
      tickDisplay: tick.display,
      tickWidth: tick.width,
      tickHeight: tick.height,
      tickStroke: tick.borderBottomWidth,
    }
  })
const browser = await chromium.launch({ headless: true })
try {
  for (const width of [1440, 390])
    for (const theme of ['light', 'dark']) {
      const label = `${width}-${theme}`
      const context = await browser.newContext({
        viewport: { width, height: 900 },
        reducedMotion: 'reduce',
      })
      await context.addInitScript((theme) => localStorage.setItem('theme', theme), theme)
      let holdPosts = false
      const held = []
      await context.route('**/*', async (route) => {
        const request = route.request(),
          url = new URL(request.url())
        if (url.origin !== origin) return route.abort()
        if (url.pathname === '/api/bootstrap') {
          const response = await route.fetch(),
            body = await response.json()
          body.ai = {
            ...body.ai,
            configured: true,
            renderer: { ...body.ai?.renderer, available: true },
          }
          return route.fulfill({ response, json: body })
        }
        if (request.method() === 'POST') {
          if (holdPosts) {
            held.push(route)
            return
          }
          return route.abort()
        }
        return route.continue()
      })
      const page = await context.newPage()
      const sendStates = async (surface, input, send, composer) => {
        await input.waitFor()
        await input.fill('')
        assert.equal(await send.isDisabled(), true, `${surface}: blank is disabled`)
        assert.equal((await appearance(send)).alpha, 0, `${surface}: blank stays unfilled`)
        await input.fill('Synthetic unsent control check')
        assert.equal(await send.isEnabled(), true, `${surface}: draft enables Send`)
        const active = await appearance(send)
        assert.equal(active.alpha, 255, `${surface}: active Send circle must be filled`)
        assert.ok(active.contrast >= 4.5, `${surface}: arrow contrast ${active.contrast}`)
        assert.ok(
          active.width >= 44 && active.height >= 44 && active.radius === '50%',
          `${surface}: circular touch target`,
        )
        await composer.screenshot({ path: `${output}/controls-${surface}-${label}.png` })
        await input.fill('')
        assert.equal(await send.isDisabled(), true)
        assert.equal((await appearance(send)).alpha, 0, `${surface}: clear restores unfilled state`)
      }

      await page.goto(`${origin}/WSP%20Interview%20Prep.html#/sessions/acc-fs-3`)
      await sendStates(
        'study',
        page.getByRole('textbox', { name: 'Your response' }),
        page.getByRole('button', { name: 'Send', exact: true }),
        page.locator('.study-session .ai-composer'),
      )
      await page.evaluate(() => {
        location.hash = '#/ask'
      })
      const ask = await (
        await page.locator('iframe[title="Coach workspace"]').elementHandle()
      ).contentFrame()
      await ask.locator('.coach-composer-input').first().waitFor()
      await ask.waitForFunction(
        (theme) => document.querySelector('.app-shell')?.dataset.theme === theme,
        theme,
      )
      await sendStates(
        'ask',
        ask.locator('.coach-composer-input').first(),
        ask.locator('.coach-send').first(),
        ask.locator('.coach-composer').first(),
      )

      await page.goto(`${origin}/WSP%20Interview%20Prep.html#/resume-builder`)
      const resume = await (
        await page.locator('iframe[title="Resume Builder workspace"]').elementHandle()
      ).contentFrame()
      await resume.locator('#startup-status').waitFor({ state: 'hidden' })
      await resume.waitForFunction(
        (theme) => document.documentElement.dataset.wspTheme === theme,
        theme,
      )
      const before = await resume.evaluate(() =>
        localStorage.getItem('ai-resume-builder:team-demo:v1'),
      )
      const count = await resume.locator('[data-library-open]').count()
      await resume.locator('[data-library-action="copy"]').first().click()
      const dialog = resume.locator('#duplicate-resume-dialog'),
        checkbox = resume.locator('#skip-resume-duplicate')
      await dialog.waitFor({ state: 'visible' })
      assert.equal(await checkbox.isChecked(), false)
      await checkbox.focus()
      await checkbox.press('Space')
      assert.equal(await checkbox.isChecked(), true, 'Space checks native checkbox')
      let check = await appearance(checkbox)
      assert.ok(
        check.outline !== 'none' && parseFloat(check.outlineWidth) >= 2,
        'Keyboard focus remains visible',
      )
      assert.ok(check.contrast >= 4.5, `${label}: checked tick contrast ${check.contrast}`)
      assert.deepEqual(
        [check.width, check.height, check.tickWidth, check.tickHeight, check.tickStroke],
        [20, 20, '9px', '5px', '2px'],
      )
      assert.ok(
        (await dialog.locator('label').boundingBox()).height >= 44,
        'Label remains touch sized',
      )
      await dialog.locator('label span').click()
      assert.equal(await checkbox.isChecked(), false, 'Label toggles checkbox')
      await checkbox.press('Space')
      assert.equal(await checkbox.isChecked(), true)
      await dialog.screenshot({ path: `${output}/controls-duplicate-${label}.png` })
      await page.emulateMedia({ forcedColors: 'active' })
      check = await appearance(checkbox)
      assert.equal(check.appearance, 'auto', 'Forced colors uses native checkbox')
      assert.equal(check.tickDisplay, 'none', 'Custom tick is hidden in forced colors')
      await page.emulateMedia({ forcedColors: 'none' })
      await dialog.getByRole('button', { name: 'Cancel', exact: true }).click()
      await dialog.waitFor({ state: 'hidden' })
      assert.equal(
        await resume.locator('[data-library-open]').count(),
        count,
        'Cancel creates no resume',
      )
      assert.equal(
        await resume.evaluate(() => localStorage.getItem('ai-resume-builder:team-demo:v1')),
        before,
        'Cancel preserves exact saved resume data',
      )
      assert.equal(
        await resume.evaluate(() =>
          localStorage.getItem('ai-resume-builder:skip-resume-duplicate-confirmation:v1'),
        ),
        null,
        'Cancel does not persist checked preference',
      )
      await resume.locator('[data-library-open]').first().click()
      await resume.locator('#tab-ai').click()
      const input = resume.locator('#coach-input'),
        send = resume.locator('#coach-send'),
        composer = resume.locator('.coach-composer').filter({ has: input })
      await sendStates('resume', input, send, composer)
      await input.fill('Synthetic cancellation check')
      holdPosts = true
      await send.click()
      const stop = resume.getByRole('button', { name: 'Stop Coach response', exact: true })
      await stop.waitFor({ state: 'visible' })
      assert.equal(await stop.isEnabled(), true, 'Pending response can be stopped')
      assert.equal(await stop.locator('.coach-stop-icon').isVisible(), true)
      const stopStyle = await appearance(stop)
      assert.ok(
        stopStyle.alpha === 255 && stopStyle.contrast >= 4.5,
        'Stop retains legible filled circle',
      )
      await composer.screenshot({ path: `${output}/controls-resume-stop-${label}.png` })
      await stop.click()
      for (const route of held) await route.abort().catch(() => {})
      holdPosts = false
      await resume.getByRole('button', { name: 'Send message to Coach', exact: true }).waitFor()
      console.log(
        `PASS ${label}: duplicate checkbox contrast/keyboard/label/forced-colors/Cancel; three Send surfaces blank/filled/cleared; Resume Stop.`,
      )
      await context.close()
    }
} finally {
  await browser.close()
}
