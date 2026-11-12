import assert from 'node:assert/strict'
import { pathToFileURL } from 'node:url'
import { resolve } from 'node:path'
// The editor adaptations in embedded.mjs/embedded.css: a card shows Tailor for job, Duplicate,
// Preview and "…"; a menu never opens with focus on Delete; Download keeps the editor (or Review)
// pane beside the paper; and a section's Rename, Show/Hide and "…" stay on its title line at every
// width. Isolated contexts on the demo library; writes are refused.
const source =
  process.env.WSP_RESUME_SOURCE || resolve(import.meta.dirname, '../.workspace-runtime/resume')
const origin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18898'
const { chromium } = await import(
  pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs'))
)
const browser = await chromium.launch({ headless: true })
const open = async ({ width = 1440, height = 900, touch = false, editorWidth } = {}) => {
  const context = await browser.newContext({
    viewport: { width, height },
    hasTouch: touch,
    isMobile: touch,
    reducedMotion: 'reduce',
  })
  await context.route('**/*', (route) =>
    route.request().method() === 'POST' ? route.abort() : route.continue(),
  )
  if (editorWidth)
    await context.addInitScript(
      (editor) =>
        localStorage.setItem(
          'ai-resume-builder:layout:v1',
          JSON.stringify({ editor, inspector: 360 }),
        ),
      editorWidth,
    )
  const page = await context.newPage()
  const errors = []
  page.on('pageerror', (error) => errors.push(error.message))
  await page.goto(`${origin}/resume-builder/?theme=light`)
  await page.locator('#startup-status').waitFor({ state: 'hidden', timeout: 30000 })
  return { context, page, errors }
}
const openEditor = async (page, touch) => {
  await page.locator('[data-library-open]').first().click()
  await page.locator('.section-editor-row').first().waitFor()
  if (touch) await page.locator('button[data-workspace-view="content"]:visible').first().click()
}
const focusIs = (page, selector) =>
  page.evaluate((selector) => document.activeElement?.matches(selector), selector)
try {
  {
    const { context, page, errors } = await open()
    // A card shows Tailor for job (only with AI on), Duplicate, Preview and "…". Its menu focuses the
    // first enabled action, or stays on "…" when that is Delete (examples can't be Default).
    const card = page.locator('.resume-library-card').first()
    assert.match(
      await card
        .locator('.library-card-actions > button')
        .evaluateAll((items) =>
          items.map((item) => item.dataset.libraryAction || item.dataset.action).join(),
        ),
      /^(tailor,)?copy,preview,item-options$/,
    )
    const first = await card
      .locator('.library-action-menu button:not(:disabled)')
      .first()
      .getAttribute('data-library-action')
    await card.locator('.library-card-more').focus()
    await page.keyboard.press('Enter')
    assert.ok(
      await card.locator('.library-action-menu').evaluate((menu) => menu.matches(':popover-open')),
    )
    assert.ok(
      await focusIs(
        page,
        first === 'delete' ? '.library-card-more' : `[data-library-action="${first}"]`,
      ),
      `Card menu opens on ${first === 'delete' ? 'More, not Delete' : first}`,
    )
    await page.keyboard.press('Tab')
    assert.ok(
      await page.evaluate(() => !!document.activeElement.closest('.library-action-menu')),
      'Tab moves into the menu',
    )
    await page.keyboard.press('Escape')

    await openEditor(page)
    // A section whose menu holds only Delete section.
    const trigger = page
      .locator('.section-editor-row > .item-actions > [data-action="item-options"]')
      .first()
    assert.equal(
      await trigger.evaluate((button) =>
        [...button.nextElementSibling.querySelectorAll('button:not(:disabled)')]
          .map((item) => item.dataset.action)
          .join(),
      ),
      'remove',
    )
    await trigger.focus()
    await page.keyboard.press('Enter')
    assert.ok(
      await focusIs(page, '[data-action="item-options"]'),
      'Section menu opens with focus on Actions, not Delete section',
    )
    await page.keyboard.press('Escape')

    for (const view of ['content', 'inspector']) {
      const mode = view === 'content' ? 'editor' : 'inspector'
      await page.locator(`button[data-workspace-view="${view}"]:visible`).first().click()
      await page.waitForFunction((mode) => document.body.dataset.workspaceMode === mode, mode)
      await page.locator('#toggle-download').click()
      assert.equal(await page.locator('#toggle-download').getAttribute('aria-expanded'), 'true')
      assert.equal(
        await page.evaluate(() => document.body.dataset.workspaceMode),
        mode,
        `Download keeps the ${mode} pane open`,
      )
      assert.ok(
        await page
          .locator(mode === 'editor' ? '#workspace-editor' : '#workspace-tab-inspector')
          .isVisible(),
      )
      await page.keyboard.press('Escape')
    }
    assert.deepEqual(errors, [])
    await context.close()
  }
  for (const layout of [
    { editorWidth: 300 },
    { editorWidth: 340 },
    { width: 390, height: 844, touch: true },
    { width: 320, height: 700, touch: true },
  ]) {
    const { context, page, errors } = await open(layout)
    await openEditor(page, layout.touch)
    const rows = await page.locator('.section-editor-row').evaluateAll((rows) =>
      rows.map((row) => {
        const title = row
          .querySelector(':scope > details > summary > strong')
          .getBoundingClientRect()
        const actions = row.querySelector(':scope > .item-actions').getBoundingClientRect()
        // With a mouse, Rename and Show/Hide show only on hover or focus, over the title line's end,
        // so there "…" (always shown) is what must sit beside the title.
        const more = row
          .querySelector(':scope > .item-actions > [data-action="item-options"]')
          .getBoundingClientRect()
        const icons = [...row.querySelectorAll(':scope > .item-actions > button')]
          .map((button) => button.dataset.action)
          .join()
        return {
          title: row.querySelector('strong').textContent.trim(),
          titleTop: title.top,
          actionsTop: actions.top,
          beside: actions.left >= title.right,
          moreBeside: more.left >= title.right,
          icons,
        }
      }),
    )
    for (const row of rows) {
      assert.equal(
        row.icons,
        'rename-section,toggle-hidden,item-options',
        `"${row.title}" shows Rename, Show/Hide and "…"`,
      )
      assert.ok(
        (layout.touch ? row.beside : row.moreBeside) && row.actionsTop - row.titleTop < 24,
        `${JSON.stringify(layout)}: "${row.title}" actions stay on its title line`,
      )
    }
    assert.deepEqual(errors, [])
    console.log(
      `PASS ${layout.editorWidth ? `1440 with a ${layout.editorWidth}px editor` : `${layout.width} touch`}: ${rows.length} section rows keep their actions on the title line.`,
    )
    await context.close()
  }
  console.log(
    'PASS: cards show Duplicate, menus never open on Delete, Download keeps the editor and Review panes open.',
  )
} finally {
  await browser.close()
}
