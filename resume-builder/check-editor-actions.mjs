import assert from 'node:assert/strict'
import { pathToFileURL } from 'node:url'
import { resolve } from 'node:path'
// The editor adaptations in embedded.mjs/embedded.css: a card shows Tailor for job, Duplicate,
// Preview and "…"; a menu never opens with focus on Delete; Download keeps the editor (or Review)
// pane beside the paper; closed sections are 64px cards 12px apart over a full-width dashed Add
// section; on every layout a section's title line holds its status, "…" and the chevron (Rename and
// Show/Hide being in its menu), the status never covers the title, and the title wraps at whole words. Isolated contexts on the demo
// library; writes are refused (the read-only /api/analyze runs so the status shows).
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
    route.request().method() === 'POST' && !route.request().url().endsWith('/api/analyze')
      ? route.abort()
      : route.continue(),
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
    // A section's menu: Rename section and Hide from resume (or Show in resume) first, Delete
    // section last; it opens on its first action, or stays on "…" when that is Delete.
    const trigger = page
      .locator('.section-editor-row > .item-actions > [data-action="item-options"]')
      .first()
    const items = await trigger.evaluate((button) =>
      [...button.nextElementSibling.querySelectorAll('button:not(:disabled)')].map((item) => ({
        action: item.dataset.action,
        label: item.textContent.trim(),
      })),
    )
    assert.equal(items.at(-1).action, 'remove', 'Delete section comes last')
    if (items.length > 1)
      assert.match(
        items.map((item) => item.label).join('|'),
        /^Rename section\|(Hide from resume|Show in resume)\|/,
      )
    await trigger.focus()
    await page.keyboard.press('Enter')
    assert.ok(
      await focusIs(
        page,
        items.length > 1
          ? '.item-action-menu:popover-open > button:first-of-type'
          : '[data-action="item-options"]',
      ),
      `Section menu opens with focus on ${items.length > 1 ? items[0].label : 'Actions, not Delete section'}`,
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
    {},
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
        // Rename and Show/Hide are not shown, so "…" is what must sit beside the title.
        const more = row
          .querySelector(':scope > .item-actions > [data-action="item-options"]')
          .getBoundingClientRect()
        const icons = [...row.querySelectorAll(':scope > .item-actions > button')]
          .map((button) => button.dataset.action)
          .join()
        return {
          title: row.querySelector('strong').textContent.trim(),
          titleTop: title.top,
          moreTop: more.top,
          moreBeside: more.left >= title.right,
          icons,
        }
      }),
    )
    for (const row of rows) {
      assert.equal(
        row.icons,
        'rename-section,toggle-hidden,item-options',
        `"${row.title}" has Rename, Show/Hide and "…" in its markup`,
      )
      assert.ok(
        row.moreBeside && row.moreTop - row.titleTop < 24,
        `${JSON.stringify(layout)}: "${row.title}" keeps "…" on its title line`,
      )
    }
    // Closed sections are 64px cards 12px apart; under them Add section is a full-width 56px dashed
    // card that turns solid on keyboard focus.
    const list = await page.evaluate(() => {
      const cards = [...document.querySelectorAll('.section-editor-row')].map((row) =>
        row.getBoundingClientRect(),
      )
      const add = document.querySelector('#add-section-bottom')
      const box = add.getBoundingClientRect()
      return {
        heights: cards.map((card) => Math.round(card.height)),
        gaps: cards.slice(1).map((card, index) => Math.round(card.top - cards[index].bottom)),
        add: {
          left: Math.round(box.left - cards[0].left),
          right: Math.round(box.right - cards[0].right),
          height: Math.round(box.height),
          border: getComputedStyle(add).borderTopStyle,
        },
      }
    })
    assert.ok(
      list.heights.every((height) => height >= 64) && list.gaps.every((gap) => gap === 12),
      `${JSON.stringify(layout)}: section cards are 64px, 12px apart (${JSON.stringify(list)})`,
    )
    assert.deepEqual(
      list.add,
      { left: 0, right: 0, height: 56, border: 'dashed' },
      `${JSON.stringify(layout)}: Add section spans the list, 56px, dashed`,
    )
    await page.locator('#add-section-bottom').focus()
    await page.keyboard.press('Shift+Tab')
    await page.keyboard.press('Tab')
    assert.deepEqual(
      await page.evaluate(() => {
        const add = document.activeElement
        return [add.id, add.matches(':focus-visible'), getComputedStyle(add).borderTopStyle]
      }),
      ['add-section-bottom', true, 'solid'],
      'Add section turns solid on keyboard focus',
    )
    // On every layout Rename and Show/Hide live in "…" (a visible row shows neither, at rest or, with
    // a mouse, on hover), the status, "…" and the chevron share the title's first line, nothing
    // touches the title's text, and the title wraps at whole words.
    {
      await page.waitForFunction(
        () =>
          document.querySelectorAll('.section-editor-row .section-check-count').length ===
          document.querySelectorAll('.section-editor-row').length,
        null,
        { timeout: 30000 },
      )
      const measure = (row) =>
        row.evaluate((row) => {
          const text = row.querySelector(':scope > details > summary > strong').firstChild
          const range = document.createRange()
          range.selectNodeContents(text)
          const lines = [...range.getClientRects()]
          const brokenWords = [...text.textContent.matchAll(/\S+/g)].filter(
            ({ index, 0: word }) => {
              range.setStart(text, index)
              range.setEnd(text, index + word.length)
              return (
                new Set([...range.getClientRects()].map((rect) => Math.round(rect.top))).size > 1
              )
            },
          )
          const shown = (selector) =>
            [...row.querySelectorAll(selector)].filter((element) =>
              element.checkVisibility({ opacityProperty: true, visibilityProperty: true }),
            )
          const hit = (a, b) =>
            a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom
          const boxes = shown(':scope > .item-actions > button, .section-check-count').map(
            (element) => element.getBoundingClientRect(),
          )
          const status = shown('.section-check-count')[0]?.getBoundingClientRect()
          const more = row
            .querySelector(':scope > .item-actions > [data-action="item-options"]')
            .getBoundingClientRect()
          const chevron = row
            .querySelector(':scope > details > summary > .disclosure-chevron')
            .getBoundingClientRect()
          const middle = (box) => box.top + box.height / 2
          const firstLine = lines[0]
          const onFirstLine = (box) =>
            !!box && middle(box) > firstLine.top - 16 && middle(box) < firstLine.bottom + 16
          return {
            title: text.textContent.trim(),
            inline: shown(
              ':scope > .item-actions > :is(.section-rename, .item-visibility:not([aria-label^="Show"]))',
            ).length,
            status: !!status,
            onTitle: boxes.some((box) => lines.some((line) => hit(box, line))),
            statusOnMore: !!status && hit(status, more),
            firstLine: onFirstLine(more) && onFirstLine(chevron),
            // Only an editor under 336px drops the status under the title.
            statusFirstLine:
              onFirstLine(status) ||
              row.closest('.editor-sections').getBoundingClientRect().width < 336,
            brokenWords: brokenWords.map(({ 0: word }) => word),
          }
        })
      for (const row of await page.locator('.section-editor-row').all()) {
        await page.mouse.move(0, 0)
        // Blur without a locator: one on ':focus' waits out its 30s timeout when nothing has focus.
        await page.evaluate(() => document.activeElement?.blur())
        const rest = await measure(row)
        const states = { rest }
        if (!layout.touch) {
          await row.locator(':scope > details > summary > strong').hover()
          states.hovered = await measure(row)
        }
        for (const [state, result] of Object.entries(states)) {
          assert.ok(
            result.inline === 0 &&
              result.status &&
              result.firstLine &&
              result.statusFirstLine &&
              !result.onTitle &&
              !result.statusOnMore &&
              !result.brokenWords.length,
            `${JSON.stringify(layout)} ${state}: "${result.title}" shows only its status, "…" and the chevron beside a whole-word title (${JSON.stringify(result)})`,
          )
        }
      }
      if (!layout.touch) await page.mouse.move(0, 0)
      // Touch opens the same menu: Rename section, Hide from resume (or Show in resume), Delete.
      if (layout.touch) {
        const more = page
          .locator('.section-editor-row > .item-actions > [data-action="item-options"]')
          .first()
        await more.click()
        assert.match(
          await page
            .locator('.item-action-menu:popover-open')
            .evaluate((menu) =>
              [...menu.querySelectorAll('button:not(:disabled)')]
                .map((item) => item.textContent.trim())
                .join('|'),
            ),
          /^Rename section\|(Hide from resume|Show in resume)\|Delete section$/,
          `${JSON.stringify(layout)}: the section menu holds Rename, Show/Hide and Delete`,
        )
        await page.keyboard.press('Escape')
      }
    }
    assert.deepEqual(errors, [])
    console.log(
      `PASS ${layout.touch ? `${layout.width} touch` : `1440 with a ${layout.editorWidth ?? 'default'}${layout.editorWidth ? 'px' : ''} editor`}: ${rows.length} section rows keep only their status, "…" and the chevron on a whole-word title's first line.`,
    )
    await context.close()
  }
  console.log(
    'PASS: cards show Duplicate, menus never open on Delete, Download keeps the editor and Review panes open.',
  )
} finally {
  await browser.close()
}
