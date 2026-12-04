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
const output = resolve('output/composers')
await mkdir(output, { recursive: true })
const browser = await chromium.launch({ headless: true })
try {
  for (const width of [1440, 390, 320, 430]) {
    const context = await browser.newContext({
      viewport: { width, height: 900 },
      reducedMotion: 'reduce',
    })
    // Never contact a generation/voice provider during this visual check.
    await context.route('**/*', (route) => {
      const url = new URL(route.request().url())
      return url.origin !== origin ||
        (route.request().method() === 'POST' &&
          /\/(?:coach|voice|proposals|intake)(?:\/|$)/.test(url.pathname))
        ? route.abort()
        : route.continue()
    })
    const page = await context.newPage()
    for (const surface of ['coach', 'resume']) {
      await page.goto(`${origin}/${surface === 'coach' ? 'coach/?view=coach' : 'resume-builder/'}`)
      if (surface === 'resume') {
        await page.locator('#startup-status').waitFor({ state: 'hidden' })
        await page.locator('[data-library-open]').first().click()
        await page.locator('#tab-ai').click()
      }
      const input = page
        .locator(surface === 'coach' ? '.coach-composer-input' : '#coach-input')
        .first()
      const composer = page.locator('.coach-composer').filter({ has: input })
      const send = page.locator(surface === 'coach' ? '.coach-send' : '#coach-send').first()
      await input.waitFor()
      await input.fill('')
      assert.equal(await send.isDisabled(), true, `${surface}: blank send disabled`)
      assert.deepEqual(
        await send.evaluate((el) => {
          const s = getComputedStyle(el)
          return [s.width, s.height, s.borderRadius]
        }),
        // The Resume Builder draws its controls at 36px; their touch target is checked below.
        surface === 'coach' ? ['44px', '44px', '50%'] : ['36px', '36px', '50%'],
      )
      for (const theme of ['dark', 'light']) {
        await page.evaluate(
          (theme) => window.postMessage({ type: 'wsp-theme', theme }, location.origin),
          theme,
        )
        await page.waitForFunction(
          ({ surface, theme }) =>
            surface === 'resume'
              ? document.documentElement.dataset.wspTheme === theme
              : document.querySelector('.app-shell').dataset.theme === theme,
          { surface, theme },
        )
        await input.fill('')
        await input.blur()
        const edge = () => composer.evaluate((el) => getComputedStyle(el).borderTopColor)
        const atRest = await edge()
        if (width === 1440 || width === 390)
          await page.screenshot({ path: resolve(output, `${surface}-${width}-${theme}-empty.png`) })
        await input.fill('Synthetic composer check')
        await input.press('Shift+Enter')
        await input.press('x')
        assert.ok((await input.inputValue()).includes('\n'), 'Shift+Enter keeps a multiline draft')
        const styles = await input.evaluate((el) => {
          const s = getComputedStyle(el),
            outer = getComputedStyle(el.closest('.coach-composer'))
          return {
            border: s.borderTopWidth,
            outline: s.outlineStyle,
            shadow: s.boxShadow,
            font: s.fontSize,
            radius: outer.borderRadius,
            ring: outer.outlineStyle,
            ringColor: outer.outlineColor,
            muted: outer
              .getPropertyValue(el.id === 'coach-input' ? '--color-muted-foreground' : '--muted')
              .trim(),
          }
        })
        assert.equal(styles.border, '0px')
        assert.equal(styles.outline, 'none')
        assert.equal(styles.shadow, 'none')
        assert.equal(styles.font, '16px')
        assert.equal(styles.radius, '28px')
        // No ring around either while typing: the Coach's pill shows only the caret (DESIGN.md "AI
        // Composer"), and the Resume Builder's hairline steps up to Control Border.
        assert.equal(styles.ring, 'none')
        if (surface === 'resume')
          assert.notEqual(await edge(), atRest, 'A stronger edge while typing')
        const geometry = await composer.evaluate((el) => {
          const box = el.getBoundingClientRect(),
            style = getComputedStyle(el)
          const controls = [...el.querySelectorAll('button')]
            .filter((button) => button.checkVisibility())
            .map((button) => {
              const box = button.getBoundingClientRect()
              const x = box.x + box.width / 2,
                y = box.y + box.height / 2
              return {
                name: button.getAttribute('aria-label'),
                box: box.toJSON(),
                // 44px across and down answer to the button, whatever size it is drawn at.
                target: [
                  [x - 21, y],
                  [x + 21, y],
                  [x, y - 21],
                  [x, y + 21],
                ].every((point) => button.contains(document.elementFromPoint(...point))),
              }
            })
          return {
            box: box.toJSON(),
            padding: style.padding,
            controls,
            viewport: innerWidth,
            overflow: document.documentElement.scrollWidth > innerWidth,
          }
        })
        assert.equal(geometry.padding, surface === 'coach' ? '4px 8px' : '8px')
        assert.ok(geometry.box.height >= (surface === 'coach' ? 54 : 76))
        assert.equal(geometry.overflow, false, `${surface}: no horizontal overflow`)
        for (const { name, box, target } of geometry.controls) {
          assert.ok(target, `${surface}: ${name} touch target`)
          assert.ok(
            box.x >= geometry.box.x && box.right <= geometry.box.right + 1,
            `${surface}: ${name} inside composer`,
          )
        }
        for (let i = 0; i < geometry.controls.length; i++)
          for (let j = i + 1; j < geometry.controls.length; j++) {
            const a = geometry.controls[i].box,
              b = geometry.controls[j].box
            assert.ok(
              a.right <= b.x || b.right <= a.x || a.bottom <= b.y || b.bottom <= a.y,
              `${surface}: controls do not overlap`,
            )
          }
        await composer.screenshot({ path: resolve(output, `${surface}-${width}-${theme}.png`) })
        await input.fill(
          'A deliberately long synthetic draft to check wrapping and usable controls. '.repeat(18),
        )
        assert.ok(
          await input.evaluate((el) => el.getBoundingClientRect().width >= 110),
          `${surface}: readable long draft`,
        )
        assert.equal(
          await page.evaluate(() => document.documentElement.scrollWidth > innerWidth),
          false,
        )
        console.log(
          JSON.stringify({
            surface,
            width,
            theme,
            ...styles,
            draftSendDisabled: await send.isDisabled(),
          }),
        )
      }
      if (surface === 'coach') {
        await page.getByRole('button', { name: 'Add attachments', exact: true }).click()
        assert.equal(
          await page
            .getByRole('button', { name: 'Add attachments', exact: true })
            .getAttribute('aria-expanded'),
          'true',
        )
        await page.keyboard.press('Escape')
        if (width === 390) {
          // Standalone (no app around it) GPT-Live can't run: the voice button stays, dimmed, and says
          // so; the Coach's removed Gemini panel never opens.
          const draft = await input.inputValue()
          const voice = page.locator('[data-coach-voice-trigger]')
          const box = await voice.boundingBox()
          assert.ok(box && box.width >= 44 && box.height >= 44, 'Voice button touch target')
          await voice.click()
          await page
            .locator('.wsp-voice-status', {
              hasText: "Voice isn't available right now. You can keep typing.",
            })
            .waitFor()
          assert.equal(
            await voice.getAttribute('aria-disabled'),
            'true',
            'Unavailable voice is dimmed',
          )
          assert.equal(await page.locator('.coach-voice-panel').count(), 0, 'No Gemini voice panel')
          assert.equal(await input.inputValue(), draft, 'Unavailable voice keeps the draft')
        }
      } else {
        await page.locator('#coach-permission').click()
        await page.getByRole('menuitemradio', { name: /Read only/ }).click()
        assert.equal(await page.locator('#coach-permission').getAttribute('data-mode'), 'read-only')
        await page.locator('#coach-permission').click()
        await page.getByRole('menuitemradio', { name: /Ask before changes/ }).click()
        assert.equal(await page.locator('#coach-permission').getAttribute('data-mode'), 'ask')
      }
    }
    await context.close()
  }
  console.log(
    'PASS: isolated Coach and Resume composers, dark/light, 1440/390/320/430, blank-send gating, multiline and long drafts, 44px touch targets without overlap, no ring on the Coach pill, attachments, unavailable voice (button kept, dimmed, status line, draft kept, no Gemini panel), and Resume permissions. No provider submissions.',
  )
} finally {
  await browser.close()
}
