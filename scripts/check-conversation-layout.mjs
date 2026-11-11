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
const longToken = 'https://example.invalid/' + 'abcdefghij'.repeat(18)
const opening = 'Synthetic tutor opening.\n\nExplain the cash flow bridge.'
const answer = 'Synthetic tutor response.\n\nKeep this paragraph separate.\n' + longToken
const student = 'Synthetic student response.\n\n' + longToken
await mkdir(output, { recursive: true })

const metrics = (locator) =>
  locator.evaluate((el) => {
    const s = getComputedStyle(el),
      r = el.getBoundingClientRect()
    // Canvas normalizes CSS color syntax, including color-mix, before contrast math.
    const canvas = document.createElement('canvas')
    canvas.width = canvas.height = 1
    const ctx = canvas.getContext('2d')
    const rgba = (color) => {
      ctx.clearRect(0, 0, 1, 1)
      ctx.fillStyle = color
      ctx.fillRect(0, 0, 1, 1)
      return [...ctx.getImageData(0, 0, 1, 1).data]
    }
    const blend = (fg, bg) =>
      fg.slice(0, 3).map((v, i) => (v * fg[3]) / 255 + bg[i] * (1 - fg[3] / 255))
    let background = [255, 255, 255]
    const ancestors = []
    for (let e = el; e; e = e.parentElement) ancestors.push(e)
    for (const e of ancestors.reverse())
      background = blend(rgba(getComputedStyle(e).backgroundColor), background)
    const luminance = (rgb) =>
      rgb
        .map((v) => {
          v /= 255
          return v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4
        })
        .reduce((n, v, i) => n + v * [0.2126, 0.7152, 0.0722][i], 0)
    const a = luminance(blend(rgba(s.color), background)),
      b = luminance(background)
    return {
      width: r.width,
      x: r.x,
      height: r.height,
      font: s.fontSize,
      line: s.lineHeight,
      weight: s.fontWeight,
      whitespace: s.whiteSpace,
      wrap: s.overflowWrap,
      scrollWidth: el.scrollWidth,
      clientWidth: el.clientWidth,
      contrast: (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05),
    }
  })
const noOverflow = async (page, label) =>
  assert.equal(
    await page.evaluate(() => document.documentElement.scrollWidth > innerWidth),
    false,
    `${label}: document overflow`,
  )
const browser = await chromium.launch({ headless: true })
try {
  for (const [width, height] of [
    [1440, 900],
    [390, 900],
    [320, 900],
    [430, 900],
    [720, 450],
  ])
    for (const theme of ['light', 'dark']) {
      const label = `${width}x${height}-${theme}`
      const context = await browser.newContext({
        viewport: { width, height },
        reducedMotion: 'reduce',
      })
      await context.addInitScript((theme) => localStorage.setItem('theme', theme), theme)
      let sessionCalls = 0
      await context.route('**/*', (route) => {
        const request = route.request(),
          url = new URL(request.url())
        if (url.origin !== origin) return route.abort()
        if (url.pathname === '/api/session' && request.method() === 'POST') {
          sessionCalls++
          const body = request.postDataJSON()
          return route.fulfill({
            json: {
              reply: body.text ? answer : opening,
              current: body.syllabus[0].id,
              updates: [],
            },
          })
        }
        if (request.method() === 'POST') return route.abort()
        return route.continue()
      })
      const page = await context.newPage()
      const errors = []
      page.on('pageerror', (error) => errors.push(error.message))
      await page.goto(`${origin}/WSP%20Interview%20Prep.html#/sessions/acc-fs-3`)
      const input = page.getByRole('textbox', { name: 'Your response', exact: true })
      await input.waitFor()
      const studyComposer = page.locator('.study-session .ai-composer')
      const studyBox = await metrics(studyComposer)
      // This fails against the old 1099px Study composer before checking new classes.
      if (width === 1440)
        assert.ok(
          Math.abs(studyBox.width - 724) < 1,
          `${label}: Study composer must be 724px, got ${studyBox.width}`,
        )
      await page.getByText(opening, { exact: true }).waitFor()
      assert.equal(await page.getByRole('button', { name: 'Send', exact: true }).isDisabled(), true)
      await input.fill('Synthetic student response.')
      await input.press('Shift+Enter')
      await input.press('Shift+Enter')
      await input.pressSequentially(longToken)
      assert.equal(
        await input.inputValue(),
        student,
        `${label}: Shift+Enter preserves draft newlines`,
      )
      await input.press('Enter')
      await page.getByText(answer, { exact: true }).waitFor()
      assert.equal(await input.inputValue(), '')
      const callsBeforeReload = sessionCalls
      await page.reload()
      await page.getByText(answer, { exact: true }).waitFor()
      assert.equal(
        sessionCalls,
        callsBeforeReload,
        `${label}: saved conversation resumes without a new tutor request`,
      )
      const saved = await page.evaluate(
        () =>
          Object.values(JSON.parse(localStorage.getItem('question-progress')).conversations)[0]
            .messages,
      )
      assert.equal(saved.find((m) => m.from === 'student').text, student)
      assert.equal(saved.at(-1).text, answer)
      for (const [role, text, line] of [
        ['coach', answer, '26.88px'],
        ['student', student, '25.6px'],
      ]) {
        const message = page
          .locator(`.study-session [data-speaker="${role}"]`)
          .filter({ hasText: text })
          .last()
        assert.equal(await message.textContent(), text, `${label}: exact ${role} text`)
        const m = await metrics(message)
        assert.deepEqual(
          [m.font, m.line, m.weight, m.whitespace, m.wrap],
          ['16px', line, '400', 'pre-wrap', 'anywhere'],
        )
        assert.ok(m.scrollWidth <= m.clientWidth + 1, `${label}: ${role} long token wraps`)
        assert.ok(m.contrast >= 4.5, `${label}: ${role} contrast ${m.contrast}`)
      }
      for (const name of ['Start dictation', 'Start voice conversation', 'Send'])
        assert.equal(await page.getByRole('button', { name, exact: true }).isVisible(), true)
      const studyInput = await metrics(input)
      assert.deepEqual(
        [studyInput.font, studyInput.line, studyInput.weight],
        ['16px', '24px', '400'],
      )
      await noOverflow(page, `Study ${label}`)
      const breadcrumb = page.getByRole('navigation', { name: 'Breadcrumb' })
      assert.ok(
        await breadcrumb.locator('ol').evaluate((el) => el.scrollWidth <= el.clientWidth + 1),
        `${label}: breadcrumbs stay within their space`,
      )
      const back = await breadcrumb.getByRole('button', { name: 'Back to Study' }).boundingBox()
      assert.ok(back.width >= 44 && back.height >= 44, `${label}: back target remains 44px`)
      if ([1440, 390].includes(width))
        await page.screenshot({ path: `${output}/conversation-study-${label}.png` })

      await page.evaluate(() => {
        location.hash = '#/ask'
      })
      const frame = await (
        await page.locator('iframe[title="Coach workspace"]').elementHandle()
      ).contentFrame()
      const askInput = frame.locator('.coach-composer-input').first()
      await askInput.waitFor()
      await frame.waitForFunction(
        (theme) => document.querySelector('.app-shell')?.dataset.theme === theme,
        theme,
      )
      const askBox = await metrics(frame.locator('.coach-composer').first())
      assert.ok(
        Math.abs(askBox.width - studyBox.width) < 1,
        `${label}: Study ${studyBox.width}px and Ask ${askBox.width}px composer widths match`,
      )
      const ask = await metrics(askInput)
      assert.deepEqual([ask.font, ask.line, ask.weight], ['16px', '24px', '400'])
      await askInput.fill('Synthetic unsent Ask Coach draft')
      await askInput.press('Shift+Enter')
      await askInput.press('x')
      assert.equal(await askInput.inputValue(), 'Synthetic unsent Ask Coach draft\nx')
      for (const name of ['Start voice conversation', 'Send'])
        assert.equal(await frame.getByRole('button', { name, exact: true }).isVisible(), true)
      assert.equal(await frame.getByLabel('Start dictation', { exact: true }).isVisible(), true)
      await noOverflow(page, `Ask host ${label}`)
      await noOverflow(frame, `Ask iframe ${label}`)
      if ([1440, 390].includes(width))
        await page.screenshot({ path: `${output}/conversation-ask-empty-${label}.png` })
      assert.deepEqual(errors, [])
      console.log(
        JSON.stringify({
          label,
          studyWidth: studyBox.width,
          askWidth: askBox.width,
          sessionCalls,
          studyText: '16px/26.88px',
          composerText: '16px/24px',
        }),
      )
      await context.close()
    }
  console.log(
    'PASS: Study multiline tutor/student messages, wrapping, contrast, save/reload, composer parity, keyboard send, and preserved audio controls. Ask checked in empty state with an unsent draft. Isolated storage; mocked tutor; all other POST/external requests blocked. 720x450 is reduced-viewport reflow, not browser zoom.',
  )
} finally {
  await browser.close()
}
