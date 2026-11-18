import assert from 'node:assert/strict'
import { pathToFileURL } from 'node:url'
import { resolve } from 'node:path'
const origin = process.env.WSP_WORKSPACE_ORIGIN
if (!['localhost', '127.0.0.1', '[::1]'].includes(URL.parse(origin ?? '')?.hostname)) {
  console.error(
    'Set WSP_WORKSPACE_ORIGIN to a running local workspace, e.g. http://127.0.0.1:<spare port>',
  )
  process.exit(1)
}
// The editor adaptations in embedded.mjs/embedded.css: a card shows Tailor for job, Duplicate,
// Preview and "…"; a menu never opens with focus on Delete; Download keeps the editor (or Review)
// pane beside the paper; the Resume | Coach | Design bar is three equal segments as wide as the
// cards; closed sections are 52px cards 16px apart (Add section 16px under the last) over a full-width dashed (8px dashes) Add
// section; on every layout a section's title line holds its status, "…" and the chevron (Rename and
// Show/Hide being in its menu), the status never covers the title, and the title wraps at whole words. Isolated contexts on the demo
// library; writes are refused (the read-only /api/analyze runs so the status shows).
const source =
  process.env.WSP_RESUME_SOURCE || resolve(import.meta.dirname, '../.workspace-runtime/resume')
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
  // Add section fits a 720px-tall window whole: its body doesn't scroll and the button is in view.
  for (const size of [
    { width: 1440, height: 720 },
    { width: 520, height: 720, touch: true },
  ]) {
    const { context, page, errors } = await open(size)
    await openEditor(page, size.touch)
    await page.locator('#add-section-bottom').click()
    await page.locator('#section-dialog').waitFor({ state: 'visible' })
    const fit = await page.evaluate(() => {
      const body = document.querySelector('#section-form .section-picker-content')
      const button = document.querySelector('#confirm-section').getBoundingClientRect()
      return {
        scroll: body.scrollHeight,
        client: body.clientHeight,
        buttonInView: button.top >= 0 && button.bottom <= innerHeight,
      }
    })
    assert.ok(
      fit.scroll <= fit.client && fit.buttonInView,
      `${JSON.stringify(size)}: Add section fits without scrolling (${JSON.stringify(fit)})`,
    )
    assert.deepEqual(errors, [])
    await context.close()
  }
  // An open bullet: Copy, Hide, "…" and the chevron share one centre line inside its header (with a
  // mouse); its formatting buttons sit on whole pixels, the same gap apart, at 1440 and 520.
  for (const size of [
    { width: 1440, height: 900 },
    { width: 520, height: 844, touch: true },
  ]) {
    const { context, page, errors } = await open(size)
    await openEditor(page, size.touch)
    const experience = page
      .locator('.section-editor-row')
      .filter({ hasText: 'Professional Experience' })
      .first()
    if (!(await experience.locator(':scope > details').evaluate((details) => details.open)))
      await experience.locator(':scope > details > summary').click()
    await experience.locator('.entry-editor > details > summary').first().click()
    const bullet = experience.locator('.bullet-editor').first()
    await bullet.locator(':scope > details > summary').click()
    const header = await bullet.evaluate((row) => {
      const summary = row.querySelector(':scope > details > summary').getBoundingClientRect()
      const controls = [
        ...row.querySelectorAll(
          ':scope > .bullet-quick-actions > button, :scope > .item-actions > button',
        ),
      ]
        .filter((control) => control.checkVisibility())
        .map((control) => control.getBoundingClientRect())
      controls.push(
        row
          .querySelector(':scope > details > summary > .disclosure-chevron')
          .getBoundingClientRect(),
      )
      controls.sort((a, b) => a.left - b.left)
      const toolbar = row.querySelector('.bullet-editor-toolbar')
      const buttons = [...toolbar.querySelectorAll('button')]
        .filter((button) => button.checkVisibility())
        .map((button) => button.getBoundingClientRect())
      return {
        centres: controls.map((box) => box.top + box.height / 2),
        pitches: controls
          .slice(1)
          .map(
            (box, index) =>
              box.left + box.width / 2 - controls[index].left - controls[index].width / 2,
          ),
        inside: controls.every((box) => box.top >= summary.top && box.bottom <= summary.bottom),
        start:
          toolbar.getBoundingClientRect().left +
          parseFloat(getComputedStyle(toolbar).borderLeftWidth),
        xs: buttons.map((box) => box.left),
        rows: new Set(buttons.map((box) => box.top)).size,
        gaps: buttons
          .slice(1)
          .map((box, index) =>
            box.top === buttons[index].top ? box.left - buttons[index].right : null,
          )
          .filter((gap) => gap !== null),
      }
    })
    if (!size.touch)
      assert.ok(
        Math.max(...header.centres) - Math.min(...header.centres) <= 0.5 &&
          header.inside &&
          header.pitches.length === 3 &&
          Math.max(...header.pitches) - Math.min(...header.pitches) <= 0.5,
        `${JSON.stringify(size)}: an open bullet's Copy, Hide, "…" and chevron share one centre line inside its header, one pitch apart (${JSON.stringify(header)})`,
      )
    // The eight 44px targets touch, from the field's inner left edge, on whole pixels, in one row.
    assert.ok(
      header.xs.every((x) => Number.isInteger(x)) &&
        header.xs[0] === header.start &&
        header.gaps.every((gap) => gap === 0) &&
        header.rows === 1,
      `${JSON.stringify(size)}: the formatting buttons touch, from the field's edge, on whole pixels, in one row (${JSON.stringify(header)})`,
    )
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
    // Closed sections are 52px cards 16px apart; 16px under them Add section is a full-width 56px card
    // whose outline is 8px dashes (a masked ::before over a transparent border) in every state: it
    // never turns solid on hover or keyboard focus.
    const outline = () =>
      page.evaluate(() => {
        const add = document.querySelector('#add-section-bottom')
        const style = getComputedStyle(add)
        const dashes = getComputedStyle(add, '::before')
        if (
          dashes.display !== 'none' &&
          dashes.maskImage.includes("stroke-dasharray='8 8'") &&
          style.borderTopStyle !== 'dashed' &&
          style.borderTopColor === 'rgba(0, 0, 0, 0)'
        )
          return 'dashed 8/8'
        return style.borderTopStyle === 'solid' && style.borderTopColor !== 'rgba(0, 0, 0, 0)'
          ? 'solid'
          : 'none'
      })
    const list = await page.evaluate(() => {
      const cards = [...document.querySelectorAll('.section-editor-row')].map((row) =>
        row.getBoundingClientRect(),
      )
      const add = document.querySelector('#add-section-bottom')
      const box = add.getBoundingClientRect()
      return {
        heights: cards.map((card) => Math.round(card.height)),
        gaps: cards.slice(1).map((card, index) => Math.round(card.top - cards[index].bottom)),
        addGap: Math.round(box.top - cards.at(-1).bottom),
        add: {
          left: Math.round(box.left - cards[0].left),
          right: Math.round(box.right - cards[0].right),
          height: Math.round(box.height),
        },
      }
    })
    assert.ok(
      list.heights.every((height) => height >= 52) &&
        list.gaps.every((gap) => gap === 16) &&
        list.addGap === 16,
      `${JSON.stringify(layout)}: section cards are 52px or taller, 16px apart, Add section 16px under them (${JSON.stringify(list)})`,
    )
    assert.deepEqual(
      { ...list.add, border: await outline() },
      { left: 0, right: 0, height: 56, border: 'dashed 8/8' },
      `${JSON.stringify(layout)}: Add section spans the list, 56px, in 8px dashes`,
    )
    // With the rail beside the paper, Resume | Coach | Design is three equal segments spanning the
    // cards' width.
    if (!layout.touch) {
      const bar = await page.evaluate(() => {
        const nav = document.querySelector('nav.workspace-navigation').getBoundingClientRect()
        const card = document.querySelector('.section-editor-row').getBoundingClientRect()
        const widths = [...document.querySelectorAll('nav.workspace-navigation > button')].map(
          (button) => Math.round(button.getBoundingClientRect().width),
        )
        return {
          segments: widths.length,
          equal: new Set(widths).size === 1,
          left: Math.round(nav.left - card.left),
          right: Math.round(nav.right - card.right),
        }
      })
      assert.deepEqual(
        bar,
        { segments: 3, equal: true, left: 0, right: 0 },
        `${JSON.stringify(layout)}: the tab bar is three equal segments as wide as the cards`,
      )
    }
    await page.locator('#add-section-bottom').focus()
    await page.keyboard.press('Shift+Tab')
    await page.keyboard.press('Tab')
    assert.deepEqual(
      [
        ...(await page.evaluate(() => [
          document.activeElement.id,
          document.activeElement.matches(':focus-visible'),
        ])),
        await outline(),
      ],
      ['add-section-bottom', true, 'dashed 8/8'],
      'Add section stays dashed on keyboard focus',
    )
    if (!layout.touch) {
      await page.locator('#add-section-bottom').hover()
      assert.equal(await outline(), 'dashed 8/8', 'Add section stays dashed on hover')
      await page.mouse.move(0, 0)
    }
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
    // A closed bullet row shows only "…" (and the chevron) even on hover: no quick action is drawn
    // over its words.
    const experience = page
      .locator('.section-editor-row')
      .filter({ hasText: 'Professional Experience' })
      .first()
    if (!(await experience.locator(':scope > details').evaluate((details) => details.open)))
      await experience.locator(':scope > details > summary').click()
    const job = experience.locator('.entry-editor').first()
    if (!(await job.locator(':scope > details').evaluate((details) => details.open)))
      await job.locator(':scope > details > summary').click()
    const bullets = job.locator('.bullet-editor:has(> details:not([open]))')
    assert.ok((await bullets.count()) > 0, `${JSON.stringify(layout)}: the job has closed bullets`)
    for (const bullet of await bullets.all()) {
      await bullet.locator(':scope > details > summary').hover()
      const shown = await bullet.evaluate((row) => {
        const words = [...row.querySelector(':scope > details > summary strong').getClientRects()]
        const actions = [
          ...row.querySelectorAll(
            ':scope > .item-actions > button, :scope > .bullet-quick-actions > *',
          ),
        ].filter((action) => action.checkVisibility())
        return {
          text: row
            .querySelector(':scope > details > summary strong')
            .textContent.trim()
            .slice(0, 40),
          actions: actions.map((action) => action.dataset.action),
          onWords: actions.some((action) => {
            const box = action.getBoundingClientRect()
            return words.some(
              (line) =>
                box.left < line.right &&
                box.right > line.left &&
                box.top < line.bottom &&
                box.bottom > line.top,
            )
          }),
        }
      })
      assert.ok(
        shown.actions.join() === 'item-options' && !shown.onWords,
        `${JSON.stringify(layout)}: hovered closed bullet "${shown.text}" shows only "…", clear of its words (${JSON.stringify(shown)})`,
      )
    }
    assert.deepEqual(errors, [])
    console.log(
      `PASS ${layout.touch ? `${layout.width} touch` : `1440 with a ${layout.editorWidth ?? 'default'}${layout.editorWidth ? 'px' : ''} editor`}: ${rows.length} section rows keep only their status, "…" and the chevron on a whole-word title's first line.`,
    )
    await context.close()
  }
  console.log(
    'PASS: Add section fits 1440x720 and 520x720 without scrolling; an open bullet keeps Copy, Hide, "…" and the chevron on one line at one pitch, its eight formatting targets touching in one row.',
  )
  console.log(
    'PASS: cards show Duplicate, menus never open on Delete, Download keeps the editor and Review panes open.',
  )
} finally {
  await browser.close()
}
