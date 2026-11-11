// Isolated local workflows; never touches saved user data or AI/Gmail providers.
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
await mkdir('output/mobile', { recursive: true })
const browser = await chromium.launch({ headless: true })
try {
  for (const theme of ['dark', 'light']) {
    const context = await browser.newContext({
      viewport: { width: 390, height: 844 },
      isMobile: true,
      hasTouch: true,
      reducedMotion: 'reduce',
    })
    context.setDefaultTimeout(30000)
    await context.addInitScript((theme) => localStorage.setItem('theme', theme), theme)
    await context.route('**/api/**', (route) =>
      route.request().method() === 'POST'
        ? route.fulfill({ status: 503, json: {} })
        : route.continue(),
    )
    await context.route('**/coach-api/**', (route) =>
      route.fulfill({ status: 503, json: { error: 'Synthetic offline provider' } }),
    )
    const page = await context.newPage()
    const errors = []
    page.on('pageerror', (e) => errors.push(e.message))
    const open = async (route) => {
      await page.goto(`${origin}/WSP%20Interview%20Prep.html#/${route}`)
      await page.locator('.app-sidebar').waitFor()
    }
    // Visited workspaces stay mounted, inert while another route is open.
    const frame = () => page.frameLocator('iframe:not([inert])')
    const shot = async (name) =>
      page.screenshot({ path: `output/mobile/flow-${name}-${theme}.png` })
    const fits = async () => {
      for (const surface of page.frames())
        assert.equal(
          await surface.evaluate(() => document.documentElement.scrollWidth > innerWidth),
          false,
        )
    }
    const menu = async (name) => {
      await page.getByRole('button', { name: 'Menu', exact: true }).click()
      await page
        .getByRole('dialog', { name: 'Navigation' })
        .getByRole('button', { name, exact: true })
        .click()
      assert.equal(await page.getByRole('dialog', { name: 'Navigation' }).count(), 0)
    }
    await open('questions')
    await page.getByRole('combobox', { name: 'Topic', exact: true }).selectOption('Valuation')
    await page.getByRole('combobox', { name: 'Topic', exact: true }).selectOption('Accounting')
    await page.getByRole('button', { name: 'Star question', exact: true }).first().click()
    // Tapping the row reveals its answer inline; Escape closes it; the chevron opens the question.
    const row = page.getByRole('button', { name: /^ACC-1\b/ })
    await row.click()
    assert.equal(
      await page
        .getByRole('region', { name: 'Answer for ACC-1', exact: true })
        .getAttribute('aria-hidden'),
      'false',
    )
    await page.keyboard.press('Escape')
    assert.equal(await row.getAttribute('aria-expanded'), 'false')
    await page.getByRole('button', { name: 'Open question ACC-1', exact: true }).click()
    const back = page.getByRole('button', { name: 'Back to Questions', exact: true })
    await back.waitFor()
    await shot('question')
    await fits()
    await back.click()
    await row.waitFor()
    await page.reload()
    await page.getByRole('button', { name: 'Unstar question', exact: true }).first().waitFor()
    await shot('question-bank')
    await fits()
    await page.getByRole('button', { name: 'Filters', exact: true }).tap()
    await page.getByRole('menuitem', { name: /Difficulty/ }).tap()
    await shot('filters')
    await fits()
    const filterMenu = await page
      .getByRole('menu', { name: 'Difficulty', exact: true })
      .boundingBox()
    assert.ok(
      filterMenu.x >= 0 && filterMenu.x + filterMenu.width <= 390,
      'Filter submenu stays on the phone',
    )
    await page.keyboard.press('Escape')
    await page.keyboard.press('Escape')

    await page.setViewportSize({ width: 390, height: 420 })
    await open('mock-interviews/new')
    const setupCard = page.getByRole('dialog')
    await setupCard.waitFor()
    await shot('mock-setup-keyboard')
    // Below desktop the conversation and card scroll together in the stage, with no inner scroller.
    assert.ok(
      (await page.locator('.mock-stage').boundingBox()).height >= 112,
      'Short-screen setup retains a readable scroll area',
    )
    assert.ok(
      (await setupCard.boundingBox()).height >= 112,
      'Short-screen choices retain a usable reading viewport',
    )
    const firstChoice = setupCard.getByRole('button', { name: /^Full interview/ })
    await firstChoice.scrollIntoViewIfNeeded()
    const choiceBox = await firstChoice.boundingBox(),
      cardBox = await setupCard.boundingBox()
    assert.ok(
      Math.min(choiceBox.y + choiceBox.height, cardBox.y + cardBox.height) -
        Math.max(choiceBox.y, cardBox.y) >=
        44,
      'An actual choice remains visible and tappable',
    )
    await page
      .getByRole('dialog')
      .getByRole('button', { name: /^Full interview/ })
      .click()
    await page.getByRole('dialog').getByRole('button', { name: 'Skip', exact: true }).click()
    await page
      .getByRole('dialog')
      .getByRole('button', { name: /^Start interview/ })
      .click()
    const answer = page.getByRole('textbox', { name: 'Your answer', exact: true })
    await answer.fill('Synthetic mobile interview answer')
    await page.setViewportSize({ width: 390, height: 420 })
    await answer.click()
    await shot('mock-keyboard')
    await fits()
    const send = page.getByRole('button', { name: 'Send', exact: true })
    // The short viewport deliberately scrolls the stage; native focus must reveal Send.
    for (let i = 0; i < 4 && !(await send.evaluate((e) => e === document.activeElement)); i++)
      await page.keyboard.press('Tab')
    assert.ok(
      await send.evaluate((e) => e === document.activeElement),
      'Send remains keyboard reachable',
    )
    const sendBox = await send.boundingBox()
    assert.ok(
      sendBox.y >= 0 && sendBox.y + sendBox.height <= 420,
      'Focused Send clears the simulated mobile keyboard',
    )
    await send.tap()
    await page.getByRole('button', { name: 'End interview', exact: true }).click()
    await page.getByRole('region', { name: 'How it went', exact: true }).waitFor()
    await page.setViewportSize({ width: 390, height: 844 })

    await open('sessions/bh-s-2')
    const study = page.getByRole('textbox', { name: 'Your response', exact: true })
    await study.fill('Synthetic saved study response')
    await study.press('Enter')
    await page.getByText('Synthetic saved study response', { exact: true }).waitFor()
    await page.reload()
    await page.getByText('Synthetic saved study response', { exact: true }).waitFor()
    await shot('study')
    await menu('Progress')
    await page.locator('.report-title').waitFor()
    await shot('report')

    await open('paper-lbo')
    await page.getByLabel('Estimated MOIC').fill('2.0')
    await page.getByLabel('Estimated IRR').fill('15')
    await page.getByRole('button', { name: 'Check answer', exact: true }).click()
    await shot('paper-lbo-answer')
    await fits()
    await page.getByRole('button', { name: 'Questions', exact: true }).click()
    await page.getByRole('heading', { name: 'Questions', exact: true }).waitFor()

    await open('networking')
    await frame()
      .getByRole('button', { name: 'Add contact', exact: true })
      .filter({ visible: true })
      .click()
    await frame().locator('#crm-field-name').fill('Mobile QA Contact')
    await frame().locator('#crm-field-email').fill('mobile-qa@example.com')
    await page.setViewportSize({ width: 390, height: 420 })
    await frame().locator('#crm-field-notes').fill('Synthetic local-only contact, no outreach.')
    await shot('networking-keyboard')
    await frame().getByRole('button', { name: 'Save contact', exact: true }).click()
    await frame().locator('#crm-dialog').waitFor({ state: 'hidden' })
    await frame()
      .getByText('Mobile QA Contact', { exact: true })
      .filter({ visible: true })
      .first()
      .waitFor()
    await page.setViewportSize({ width: 390, height: 844 })
    await page.reload()
    await frame()
      .getByText('Mobile QA Contact', { exact: true })
      .filter({ visible: true })
      .first()
      .waitFor()
    await shot('networking-saved')
    await fits()

    await open('resume-builder')
    await frame().locator('[data-library-open]').first().click()
    await frame().locator('#tab-content').click()
    await frame()
      .getByText('Personal information', { exact: true })
      .filter({ visible: true })
      .click()
    await shot('resume-editor')
    await fits()
    await frame().locator('#tab-design').click()
    assert.ok(
      (
        await frame()
          .locator('.design-group select')
          .evaluateAll((nodes) =>
            nodes
              .filter((e) => e.getClientRects().length)
              .map((e) => getComputedStyle(e).backgroundRepeat),
          )
      ).every((value) => value === 'no-repeat'),
      'Design selector icons must not tile',
    )
    await shot('resume-design')
    await frame().locator('#tab-content').click()
    // 200% text scaling, without changing document dimensions or stored data.
    await page.addStyleTag({ content: 'html {font-size:200% !important}' })
    await frame()
      .locator('html')
      .evaluate((e) => e.style.setProperty('font-size', '200%', 'important'))
    await shot('resume-text-200')
    await fits()
    const editBox = await frame().locator('#preview-edit').boundingBox()
    const downloadBox = await frame().locator('#toggle-download').boundingBox()
    assert.ok(
      editBox.x + editBox.width <= downloadBox.x || editBox.y + editBox.height <= downloadBox.y,
      'Enlarged editor actions never overlap',
    )
    await open('books')
    await shot('books')
    await page.getByRole('button', { name: 'Menu', exact: true }).click()
    await shot('navigation')
    await page.keyboard.press('Escape')
    assert.deepEqual(errors, [])
    await context.close()
  }
  console.log(
    'PASS: mobile topic selection, inline answer reveal, question page, star persistence, mock setup/send/end, study save/reload, Progress, Paper LBO answer/back, Networking save/reload and short viewport forms, resume editor, enlarged text, Books and full-screen navigation. AI uses explicit offline responses; isolated local storage.',
  )
} finally {
  await browser.close()
}
