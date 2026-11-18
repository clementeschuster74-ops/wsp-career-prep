import assert from 'node:assert/strict'
import { pathToFileURL } from 'node:url'
import { resolve } from 'node:path'
// Measured spacing in embedded.css (round 5): the paper never moves when a bullet is selected; the
// top bar's controls sit on whole pixels at their set gaps; Add buttons start on the title edge; the
// selection toolbar, Coach starters, Design swatches and library chips keep their 4px gaps; the
// Review header stack is 16px apart, its actions share one column, the step bar spans the content
// edges, the score switch has no outline, an open row's explanation runs the full width and the
// footer is three 44px rows. Review's dividers: text sits 24px under a check row's divider and 16px
// from a section divider; a button sits 16px over one. The library's tabs, search and Find jobs share
// one centre line, and a narrow window gives each swatch a 44px cell. Isolated contexts on the demo
// library; writes and AI calls are refused (the read-only /api/analyze runs so Review has checks).
const source =
  process.env.WSP_RESUME_SOURCE || resolve(import.meta.dirname, '../.workspace-runtime/resume')
const origin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18898'
const { chromium } = await import(
  pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs'))
)
const browser = await chromium.launch({ headless: true })
const near = (a, b, tolerance = 0.5) => Math.abs(a - b) <= tolerance
try {
  const context = await browser.newContext({
    viewport: { width: 1440, height: 900 },
    reducedMotion: 'reduce',
  })
  await context.route('**/*', (route) =>
    route.request().method() === 'POST' && !route.request().url().endsWith('/api/analyze')
      ? route.abort()
      : route.continue(),
  )
  const page = await context.newPage()
  const errors = []
  page.on('pageerror', (error) => errors.push(error.message))
  await page.goto(`${origin}/resume-builder/?theme=light`)
  await page.locator('#startup-status').waitFor({ state: 'hidden', timeout: 30000 })
  const view = async (name) => {
    await page.locator(`button[data-workspace-view="${name}"]:visible`).first().click()
    await page.waitForTimeout(400)
  }

  // 38, 39: library chips 4px apart, the first icon on the card title's text edge.
  const chips = await page
    .locator('.resume-library-card')
    .first()
    .evaluate((card) => {
      const buttons = [...card.querySelectorAll('.library-card-actions > button')]
        .filter((button) => button.checkVisibility() && !button.matches('.library-card-more'))
        .map((button) => button.getBoundingClientRect())
      const title = document.createRange()
      title.selectNodeContents(card.querySelector('.resume-library-card-copy strong'))
      const icon = getComputedStyle(card.querySelector('.library-card-actions > button'))
      return {
        gaps: buttons.slice(1).map((box, index) => box.left - buttons[index].right),
        iconX: buttons[0].left + parseFloat(icon.paddingLeft),
        titleX: title.getClientRects()[0].left,
      }
    })
  assert.ok(
    chips.gaps.every((gap) => near(gap, 4)) && near(chips.iconX, chips.titleX),
    `library chips sit 4px apart from the title's edge (${JSON.stringify(chips)})`,
  )

  // R6: the tab label's glyphs sit level with Find jobs' label, and Find jobs shares the search
  // field's centre line.
  const centres = await page.evaluate(() => {
    const middle = (box) => box.top + box.height / 2
    const glyphs = (node) => {
      const range = document.createRange()
      range.selectNodeContents(node)
      return middle([...range.getClientRects()].find((rect) => rect.width > 0))
    }
    const tab = document.querySelector('.resume-library-tabs button')
    const jobs = document.querySelector('#resume-library-jobs')
    return {
      boxes: [
        middle(document.querySelector('#resume-library-search').getBoundingClientRect()),
        middle(jobs.getBoundingClientRect()),
      ],
      labels: [glyphs(tab.firstChild), glyphs(jobs.querySelector('span') || jobs)],
    }
  })
  assert.ok(
    centres.boxes.every((centre) => near(centre, centres.boxes[0])) &&
      near(centres.labels[0], centres.labels[1]),
    `the library's tabs, search and Find jobs share one centre line (${JSON.stringify(centres)})`,
  )

  await page.locator('[data-library-open]').first().click()
  await page.locator('.section-editor-row').first().waitFor()
  await page.waitForTimeout(600)

  // 2, 4, 5: the bar's picker is 44px on a whole pixel, Undo, Redo and "…" 4px apart, Preview and
  // Review two equal whole-pixel segments.
  const bar = await page.evaluate(() => {
    const box = (selector) => document.querySelector(selector).getBoundingClientRect()
    return {
      picker: box('#resume-picker'),
      gaps: [
        box('#redo').left - box('#undo').right,
        box('#toggle-header-tools').left - box('#redo').right,
      ],
      segments: ['#workspace-tab-preview', '#workspace-tab-inspector'].map((id) => box(id)),
    }
  })
  assert.ok(
    bar.picker.height === 44 && Number.isInteger(bar.picker.top),
    `the resume picker is 44px on a whole pixel (${JSON.stringify(bar.picker)})`,
  )
  assert.deepEqual(bar.gaps, [4, 4], 'Undo, Redo and "…" sit 4px apart')
  assert.ok(
    bar.segments[0].width === bar.segments[1].width &&
      bar.segments.every((box) => Number.isInteger(box.left) && Number.isInteger(box.width)),
    `Preview and Review are equal whole-pixel segments (${JSON.stringify(bar.segments)})`,
  )

  // 11: every Add button's first mark (its plus, or Add detail's label) on its level's title edge.
  await page.evaluate(() => {
    for (const details of document.querySelectorAll('.section-editor-row > details'))
      details.open = true
    for (const details of document.querySelectorAll('.entry-editor > details')) details.open = true
  })
  await page.waitForTimeout(300)
  const adds = await page.evaluate(() =>
    [...document.querySelectorAll('[data-action="add-bullet"], [data-action="add-detail"]')]
      .filter((button) => button.checkVisibility())
      .map((button) => {
        const entry = button.closest('.entry-editor')
        const title = entry
          .querySelector(':scope > details > summary strong')
          .getBoundingClientRect().left
        const mark = button.querySelector('svg')
        const range = document.createRange()
        range.selectNodeContents(button)
        const x = mark ? mark.getBoundingClientRect().left : range.getClientRects()[0].left
        return { action: button.dataset.action, x, title }
      }),
  )
  assert.ok(
    adds.length > 0 && adds.every((add) => near(add.x, add.title)),
    `Add buttons start on the title edge (${JSON.stringify(adds)})`,
  )

  // 1, 15: selecting a bullet leaves the paper where it was; its tools sit 4px apart.
  const paper = () =>
    page.evaluate(() => JSON.stringify(document.querySelector('#preview').getBoundingClientRect()))
  const before = await paper()
  await page.locator('#preview').getByText('Screened 120 strategic').first().click()
  await page.locator('#preview-refine-tools').waitFor({ state: 'visible' })
  await page.waitForTimeout(300)
  assert.equal(await paper(), before, 'the paper does not move when a bullet is selected')
  const tools = await page.evaluate(() => {
    const buttons = ['selection-refine', 'selection-fit', 'selection-open-section']
      .map((id) => document.getElementById(id))
      .filter((button) => button.checkVisibility())
      .map((button) => button.getBoundingClientRect())
    return buttons.slice(1).map((box, index) => box.left - buttons[index].right)
  })
  assert.ok(
    tools.length > 0 && tools.every((gap) => near(gap, 4)),
    `the selection tools sit 4px apart (${tools})`,
  )
  await page.keyboard.press('Escape')

  // 33: with a mouse, Design swatches are 28px, 4px apart (a 32px pitch), on whole pixels.
  await view('design')
  await page.evaluate(() => {
    for (const details of document.querySelectorAll('.design-group')) details.open = true
  })
  const swatches = await page
    .locator('.design-colors')
    .first()
    .evaluate((row) =>
      [...row.children]
        .filter((swatch) => swatch.checkVisibility())
        .map((swatch) => swatch.getBoundingClientRect()),
    )
  assert.ok(
    swatches.every((box) => box.width === 28 && Number.isInteger(box.left)) &&
      swatches
        .slice(1)
        .every(
          (box, index) => box.top !== swatches[index].top || box.left - swatches[index].right === 4,
        ),
    `swatches are 28px, 4px apart, on whole pixels (${JSON.stringify(swatches.map((box) => box.left))})`,
  )

  // 18: Coach's starters 4px apart.
  await view('ai')
  const starters = await page.evaluate(() => {
    const rows = [...document.querySelectorAll('.coach-starters .coach-action')]
      .filter((row) => row.checkVisibility())
      .map((row) => row.getBoundingClientRect())
    return rows.slice(1).map((box, index) => box.top - rows[index].bottom)
  })
  assert.ok(
    starters.length === 3 && starters.every((gap) => gap === 4),
    `Coach's starters sit 4px apart (${starters})`,
  )

  // 23, 26, 27, 46, 50, 51: Review.
  await view('inspector')
  await page.locator('#issue-list .check-row').first().waitFor({ timeout: 30000 })
  await page.waitForTimeout(500)
  // A text's line box: inside the padding, centred in a centring flex row.
  const dividers = () =>
    page.evaluate(() => {
      const line = (element) => {
        const style = getComputedStyle(element)
        const box = element.getBoundingClientRect()
        const top = parseFloat(style.paddingTop) + parseFloat(style.borderTopWidth)
        const bottom = parseFloat(style.paddingBottom) + parseFloat(style.borderBottomWidth)
        const height = parseFloat(style.lineHeight)
        if (style.display.includes('flex') && style.alignItems === 'center') {
          const start = box.top + top + (box.height - top - bottom - height) / 2
          return [start, start + height]
        }
        return [box.top + top, box.bottom - bottom]
      }
      const visible = (element) => (element?.checkVisibility() ? element : null)
      const out = {}
      const passed = visible(document.querySelector('#issue-list > .check-passed-all'))
      if (passed) {
        const rows = [...document.querySelectorAll('#issue-list .check-list > .check-row')].filter(
          (row) => row.checkVisibility(),
        )
        const above = rows.length
          ? rows.at(-1).getBoundingClientRect().bottom
          : document.querySelector('.review-detail-tabs').getBoundingClientRect().bottom
        const text = line(passed.querySelector('summary'))
        const next = visible(passed.nextElementSibling) || document.querySelector('.score-footer')
        const divider = next.getBoundingClientRect().top
        out.passed = [
          text[0] - above,
          divider - passed.getBoundingClientRect().bottom,
          divider - text[1],
        ]
      }
      const footer = document.querySelector('.score-footer').getBoundingClientRect().top + 1
      const read = document.querySelector('.ats-read > summary')
      out.footer = [read.getBoundingClientRect().top - footer, line(read)[0] - footer]
      const consistency = visible(document.querySelector('#panel-consistency'))
      if (consistency) {
        const summary = line(document.querySelector('#consistency-summary'))
        const coverage = document.querySelector('.consistency-coverage > summary')
        const text = line(coverage)
        let next = consistency.nextElementSibling
        while (next && !next.checkVisibility()) next = next.nextElementSibling
        const divider = next.getBoundingClientRect().top
        const button = [...document.querySelectorAll('#issue-list .ats-section button')].find(
          (item) => item.checkVisibility(),
        )
        out.consistency = [
          text[0] - summary[1],
          divider - coverage.getBoundingClientRect().bottom,
          divider - text[1],
          button && consistency.getBoundingClientRect().top - button.getBoundingClientRect().bottom,
        ]
      }
      return out
    })
  const round = (values) => values.map((value) => Math.round(value * 100) / 100)
  const assertDividers = (measured, where) => {
    assert.ok(
      measured.passed && round(measured.passed).every((v, i) => near(v, [24, 4, 16][i], 0.05)),
      `${where}: Passed sits 24px under the line above, its row 4px (text 16px) over the next divider (${measured.passed})`,
    )
    assert.ok(
      round(measured.footer).every((v, i) => near(v, [4, 16][i], 0.05)),
      `${where}: the footer's first row sits 4px (text 16px) under its divider (${measured.footer})`,
    )
  }
  assertDividers(await dividers(), 'section step')

  const review = await page.evaluate(() => {
    const box = (selector) => document.querySelector(selector).getBoundingClientRect()
    const title = document.querySelector('#review-step-title')
    const caption = box('#review-score-caption')
    const fix = box('#review-with-ai')
    const content = box('#issue-list')
    const rows = [...document.querySelectorAll('#issue-list .check-row')].filter(
      (row) => row.checkVisibility() && row.querySelector(':scope > .check-actions:not(:empty)'),
    )
    const first = rows[0]?.querySelector('.check-detail')
    if (first) first.open = true
    const why = first?.querySelector('.check-why')?.getBoundingClientRect()
    const whyBottom =
      why &&
      why.bottom - parseFloat(getComputedStyle(first.querySelector('.check-why')).paddingBottom)
    const rowDivider = first && first.closest('li').getBoundingClientRect().bottom - 1
    const steps = [...document.querySelectorAll('.check-step-button')].filter((step) =>
      step.checkVisibility(),
    )
    const footer = document.querySelector('.score-footer')
    const quiet = ['.ats-read > summary', '.score-rubric > summary', '#reanalyze'].map((selector) =>
      box(selector),
    )
    const track = getComputedStyle(document.querySelector('.score-summary'))
    return {
      stack: [
        caption.top - box('#score-summary').bottom,
        fix.top - caption.bottom,
        title.getBoundingClientRect().top +
          parseFloat(getComputedStyle(title).paddingTop) -
          fix.bottom,
      ],
      actionRights: rows.map(
        (row) => row.querySelector('.check-actions button').getBoundingClientRect().right,
      ),
      titleMeasures: rows.map((row) => {
        const summary = row.querySelector('.check-detail > summary')
        return summary.clientWidth - parseFloat(getComputedStyle(summary).paddingRight)
      }),
      content: [content.left, content.right],
      why: why && [why.left, why.right],
      openRow: why && rowDivider - whyBottom,
      firstTitle: rows[0]?.querySelector('.check-title').getBoundingClientRect().left,
      steps: steps.map((step) => ({
        dir: step.dataset.dir,
        left: step.getBoundingClientRect().left,
        right: step.getBoundingClientRect().right,
        margin: getComputedStyle(step).marginLeft,
      })),
      footer: {
        heights: quiet.map((item) => item.height),
        gaps: quiet.slice(1).map((item, index) => item.top - quiet[index].bottom),
      },
      track: [track.boxShadow, track.outlineStyle],
    }
  })
  assert.deepEqual(review.stack, [16, 16, 16], 'the Review header stack is 16px apart')
  assert.ok(
    review.actionRights.every((right) => near(right, review.content[1])) &&
      new Set(review.titleMeasures).size <= 1,
    `failing rows share one action column and one title measure (${JSON.stringify(review)})`,
  )
  assert.ok(
    review.why && near(review.why[0], review.firstTitle) && near(review.why[1], review.content[1]),
    `an open row's explanation runs from the title edge to the content edge (${JSON.stringify(review.why)})`,
  )
  for (const step of review.steps)
    assert.ok(
      step.margin === '0px' &&
        (step.dir === 'prev'
          ? near(step.left, review.content[0])
          : near(step.right, review.content[1])),
      `the step buttons sit on the content edges with no margin (${JSON.stringify(review.steps)})`,
    )
  assert.ok(
    near(review.openRow, 24, 0.05),
    `an open row's explanation ends 24px over the row's divider (${review.openRow})`,
  )
  assert.ok(
    review.footer.heights.every((height) => height === 44) &&
      review.footer.gaps.every((gap) => gap === 0),
    `the footer is three 44px rows (${JSON.stringify(review.footer)})`,
  )
  assert.deepEqual(review.track, ['none', 'none'], 'the score switch has no outline')

  // R1, R2, R3, R5 on Whole page: What's checked 16px under its summary, its row 4px (text 16px)
  // over the next divider, the AI quality review's button 16px over the consistency divider.
  const next = page.locator('.check-step-button[data-dir="next"]')
  while (await next.count()) {
    await next.click()
    await page.waitForTimeout(250)
  }
  await page.waitForTimeout(500)
  const whole = await dividers()
  assertDividers(whole, 'Whole page')
  assert.ok(
    whole.consistency &&
      round(whole.consistency).every((v, i) => near(v, [16, 4, 16, 16][i], 0.05)),
    `Whole page: What's checked spacing and the quality button (${whole.consistency})`,
  )

  // Swatch pitch: below 700px each 28px swatch is centred in a 44px cell, across and down.
  await page.setViewportSize({ width: 520, height: 900 })
  await view('design')
  await page.evaluate(() => {
    for (const details of document.querySelectorAll('.design-group')) details.open = true
  })
  const cells = await page
    .locator('.design-colors')
    .first()
    .evaluate((row) => {
      const origin = row.getBoundingClientRect()
      return [...row.children]
        .filter((swatch) => swatch.checkVisibility())
        .map((swatch) => {
          const box = swatch.getBoundingClientRect()
          return [box.width, box.left - origin.left, box.top - origin.top]
        })
    })
  assert.ok(
    cells.length > 0 &&
      cells.every(
        ([width, x, y]) => width === 28 && (x - 8) % 44 === 0 && (y - 8) % 44 === 0 && y >= 8,
      ) &&
      new Set(cells.map(([, , y]) => y)).size > 1,
    `narrow swatches sit centred in 44px cells (${JSON.stringify(cells)})`,
  )

  assert.deepEqual(errors, [])
  await context.close()
  console.log(
    "PASS: the paper stays put on selection; bar, Add buttons, selection tools, swatches (32px with a mouse, 44px cells when narrow), starters, chips, the library header's centre line and the Review panel's dividers keep their measured spacing.",
  )
} finally {
  await browser.close()
}
