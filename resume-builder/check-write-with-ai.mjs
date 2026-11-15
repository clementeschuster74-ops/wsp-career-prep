import assert from 'node:assert/strict'
import { pathToFileURL } from 'node:url'
import { resolve } from 'node:path'
// Write with AI on a job or a section (app.js via scripts/resume-app.patch): experience sections show
// the button when AI is on; the dialog lists the visible bullets with text in page order (grouped by
// job in a section) and focuses its title; a failed rewrite reads "This one didn’t work." with Use
// disabled; Cancel returns focus; a hidden section only toasts; a job with no written bullet sends the
// Coach interview at once. Fit line (selection toolbar, stubbed engine): it asks for the current lines
// only; after a miss, one line fewer runs only from its own button; Discard leaves storage
// byte-identical and sends nothing; Keep stores the suggestion and one undo restores the original.
// A bullet's "…" menu carries its row actions in order; Rewrite with AI opens the bullet's dialog, Copy
// writes its text, Hide flips to Show, and an open bullet leaves out Edit bullet.
// Needs a workspace with AI configured. Isolated context on the demo library; POSTs are refused.
const source =
  process.env.WSP_RESUME_SOURCE || resolve(import.meta.dirname, '../.workspace-runtime/resume')
const origin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18898'
const { chromium } = await import(
  pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs'))
)
const browser = await chromium.launch({ headless: true })
try {
  const context = await browser.newContext({
    viewport: { width: 1440, height: 900 },
    reducedMotion: 'reduce',
  })
  const posts = []
  await context.route('**/*', (route) => {
    if (route.request().method() !== 'POST') return route.continue()
    posts.push(new URL(route.request().url()).pathname)
    return route.abort()
  })
  const page = await context.newPage()
  const errors = []
  page.on('pageerror', (error) => errors.push(error.message))
  await page.goto(`${origin}/resume-builder/?theme=light`)
  await page.locator('#startup-status').waitFor({ state: 'hidden', timeout: 30000 })
  assert.ok(
    await page.evaluate(async () => (await (await fetch('/api/bootstrap')).json()).ai?.configured),
    'This check needs a workspace with AI configured.',
  )
  await page.locator('[data-library-open]').first().click()
  await page.locator('.section-editor-row').first().waitFor()
  await page.evaluate(() =>
    document.querySelectorAll('#editor-sections details').forEach((item) => (item.open = true)),
  )
  const sections = await page
    .locator('.section-editor-row')
    .evaluateAll((rows) =>
      rows.map((row) => [
        row.querySelector('summary strong').firstChild.textContent.trim(),
        !!row.querySelector(':scope [data-action="write-section"]'),
      ]),
    )
  for (const [title, shown] of sections)
    assert.equal(
      shown,
      ['Professional Experience', 'Leadership and Extracurriculars'].includes(title),
      `${title}: Write with AI only on sections with bullets`,
    )
  const bulletsOf = (locator) =>
    locator
      .locator('.bullet-editor .bullet-heading-preview')
      .evaluateAll((items) => items.map((item) => item.textContent))
  const dialog = page.locator('#write-ai-dialog')
  const nowTexts = () => dialog.locator('.write-ai-now').allInnerTexts()

  // A job: one row per bullet, in page order; the title takes focus.
  const job = page.locator('.entry-editor', {
    has: page.locator('summary', { hasText: 'Harrowgate Partners' }),
  })
  const opener = job.locator('[data-action="write-bullets"]')
  await opener.click()
  await dialog.waitFor({ state: 'visible' })
  assert.equal(await page.evaluate(() => document.activeElement.id), 'write-ai-title')
  assert.equal(await page.locator('#write-ai-target').innerText(), 'Harrowgate Partners')
  assert.deepEqual(await nowTexts(), await bulletsOf(job))
  // POSTs are refused here, so every row fails and nothing can be applied.
  await page.waitForFunction(
    () => document.querySelector('#write-ai-progress').textContent === '4 of 4 written',
  )
  assert.equal(await dialog.getByText('This one didn’t work.').count(), 4)
  assert.equal(await dialog.getByRole('button', { name: 'Try again' }).count(), 4)
  assert.equal(await page.locator('#write-ai-apply').innerText(), 'Use 0 rewrites')
  assert.ok(await page.locator('#write-ai-apply').isDisabled())
  await page.locator('#write-ai-cancel').click()
  await dialog.waitFor({ state: 'hidden' })
  await page.waitForFunction(() => document.activeElement?.dataset.action === 'write-bullets')

  // A section: rows grouped under each job's name.
  const section = page.locator('.section-editor-row', {
    has: page.locator('summary', { hasText: 'Leadership and Extracurriculars' }),
  })
  await section.locator('[data-action="write-section"]').click()
  await dialog.waitFor({ state: 'visible' })
  assert.deepEqual(await dialog.locator('.write-ai-group > h3').allInnerTexts(), [
    'Halbrook Investment Banking Society',
    'Calder Student Managed Fund',
  ])
  assert.deepEqual(await nowTexts(), await bulletsOf(section))
  await page.keyboard.press('Escape')
  await dialog.waitFor({ state: 'hidden' })

  // A hidden section isn't on the page: no dialog, no Coach request, a toast says why.
  // With a mouse, Hide lives in the section's "…" menu.
  await section.locator(':scope > .item-actions > [data-action="item-options"]').click()
  await section
    .locator(':scope > .item-actions > .item-action-menu > [data-action="toggle-hidden"]')
    .click()
  await page.waitForFunction(() =>
    [...document.querySelectorAll('.section-editor-row.is-hidden summary')].some((summary) =>
      summary.textContent.includes('Leadership and Extracurriculars'),
    ),
  )
  posts.length = 0
  await section.locator('[data-action="write-section"]').click()
  await page.waitForTimeout(500)
  assert.ok(!(await dialog.isVisible()), 'no dialog for a hidden section')
  assert.equal(
    await page.locator('#toast').innerText(),
    'This is hidden on your resume. Show it first to use Write with AI.',
  )
  assert.ok(
    !posts.some((path) => /^\/api\/(proposals|coach)/.test(path)),
    `no AI request (${posts.join()})`,
  )

  // A job with no written bullet: the Coach interview is sent at once, not left in the composer.
  posts.length = 0
  await page
    .locator('.section-editor-row', {
      has: page.locator('summary', { hasText: 'Professional Experience' }),
    })
    .locator('[data-action="add-entry"]')
    .click()
  const blank = page
    .locator('.entry-editor', { has: page.locator('summary', { hasText: 'New experience' }) })
    .last()
  await blank.evaluate((entry) => (entry.querySelector('details').open = true))
  await blank.locator('[data-action="write-bullets"]').click()
  await page.waitForFunction(() => document.body.dataset.workspaceView === 'ai')
  await page.waitForTimeout(500)
  assert.ok(!(await dialog.isVisible()), 'no dialog without written bullets')
  assert.ok(
    posts.some((path) => path.startsWith('/api/coach')),
    `the Coach request was sent (${posts.join()})`,
  )
  assert.deepEqual(errors, [])
  await context.close()

  // Fit line in the selection toolbar: filling the two current lines misses (stubbed), so the card asks
  // for a detail with focus in its box; "Fit on 1 line instead" then asks for one line and previews a
  // recorded fitting suggestion on the paper; Discard leaves the stored library byte-identical; Keep
  // stores it as one undoable edit.
  const fitContext = await browser.newContext({
    viewport: { width: 1440, height: 900 },
    reducedMotion: 'reduce',
  })
  const fitPosts = [],
    fitTargets = []
  let fitMisses = 0,
    plainMiss = false
  await fitContext.route('**/*', (route) => {
    if (route.request().method() !== 'POST') return route.continue()
    const path = new URL(route.request().url()).pathname
    if (path !== '/api/proposals') {
      fitPosts.push(path)
      return route.abort()
    }
    const goalLines = JSON.parse(route.request().postData()).goalLines ?? null
    fitTargets.push(goalLines)
    if (goalLines !== 1) {
      fitMisses += 1
      return route.fulfill({
        status: 422,
        json: {
          error: {
            code: 'AI_LAYOUT_MISS',
            message: 'No rewrite fits the line and margin yet.',
            // The ask carries needsDetail (the second also the shortfall in characters); a miss at the
            // deadline after the line was reached carries neither and is the plain "could not fit".
            diagnostics: {
              targetLines: 2,
              ...(plainMiss ? {} : { needsDetail: 'Nothing true from the resume fills the line.' }),
              ...(fitMisses > 1 && !plainMiss ? { neededCharacters: 97 } : {}),
            },
          },
        },
      })
    }
    const text =
      'Spread financials for 22 middle-market borrowers and calculated leverage, coverage, covenant headroom for yearly review'
    const layout = {
      measurable: true,
      lines: 1,
      availableWidthPt: 520.5,
      lastLineAdvancePt: 518.19,
      lastLineGapPt: 2.31,
      rightEdgeGapPt: 2.31,
      horizontalOverflow: false,
      forcedWordBreak: false,
    }
    return route.fulfill({
      json: {
        fitMode: 'margin',
        targetLines: 1,
        nodeId: JSON.parse(route.request().postData()).nodeId,
        options: [
          {
            id: 'proposal-fit',
            kind: 'strongest',
            text,
            layout: { html: layout, pdf: layout, fits: true },
            formatting: null,
          },
        ],
      },
    })
  })
  const fitPage = await fitContext.newPage()
  fitPage.on('pageerror', (error) => errors.push(error.message))
  await fitPage.goto(`${origin}/resume-builder/?theme=light`)
  await fitPage.locator('#startup-status').waitFor({ state: 'hidden', timeout: 30000 })
  await fitPage.locator('[data-library-open]').first().click()
  const found = fitPage.locator('#preview .resume-bullet', {
    hasText: 'Spread financial statements for 22',
  })
  await found.waitFor()
  const fitBullet = fitPage.locator(
    `#preview [data-draggable-node="${await found.getAttribute('data-draggable-node')}"]`,
  )
  const paperText = () => fitBullet.locator('.bullet-text').textContent()
  const stored = () =>
    fitPage.evaluate(() => localStorage.getItem('ai-resume-builder:team-demo:v1'))
  const original = await paperText()
  const fitOnce = async (status, detailStatus) => {
    const box = await fitBullet.locator('.bullet-text').boundingBox()
    await fitPage.mouse.dblclick(box.x + 12, box.y + 5)
    await fitPage.locator('#selection-fit').click()
    await fitPage.waitForFunction(
      () => document.querySelector('#preview-refine-tools').dataset.fit === 'ask',
    )
    assert.deepEqual(
      fitTargets.splice(0),
      [null],
      'Fit line asks for the current lines and tries no shorter target by itself',
    )
    assert.equal(await fitPage.locator('#fit-status').textContent(), status)
    assert.equal(await fitPage.evaluate(() => document.activeElement.id), 'fit-detail')
    if (detailStatus) {
      // A request that already carried a detail asks for more of it.
      await fitPage.locator('#fit-detail').fill('in Excel')
      await fitPage.locator('#fit-detail-go').click()
      await fitPage.waitForFunction(
        (text) => document.querySelector('#fit-status').textContent === text,
        detailStatus,
      )
      assert.deepEqual(fitTargets.splice(0), [null], 'The detail is sent for the current lines')
    }
    assert.equal(await fitPage.locator('#fit-shorten').textContent(), 'Fit on 1 line instead')
    await fitPage.locator('#fit-shorten').click()
    await fitPage.waitForFunction(
      () => document.querySelector('#preview-refine-tools').dataset.fit === 'review',
    )
    assert.deepEqual(fitTargets.splice(0), [1], 'Fit on 1 line instead asks for one line')
    assert.equal(await fitPage.locator('#fit-status').textContent(), 'Now fits on 1 line.')
    assert.equal(await paperText(), await fitPage.locator('#fit-text').textContent())
  }
  await fitPage.waitForTimeout(1500)
  const before = await stored()
  fitPosts.length = 0
  await fitOnce('Nothing else on your resume fills this line. Add a detail to fill it.')
  await fitPage.locator('#fit-discard').click()
  await fitPage.waitForTimeout(1000)
  assert.equal(await paperText(), original, 'Discard restores the bullet on the paper')
  assert.equal(await stored(), before, 'Discard leaves the stored library byte-identical')
  assert.deepEqual(fitPosts, [], 'Discard sends nothing')
  await fitOnce(
    'Filling this line takes about 95 more characters. Add a detail to fill it.',
    'Filling this line takes about 95 more characters. Add more detail to fill it.',
  )
  const kept = await fitPage.locator('#fit-text').textContent()
  await fitPage.locator('#fit-keep').click()
  await fitPage.waitForFunction(
    (text) => localStorage.getItem('ai-resume-builder:team-demo:v1').includes(text),
    kept,
  )
  assert.equal(
    await fitPage.evaluate(() => document.querySelector('#preview-refine-tools').dataset.fit),
    undefined,
  )
  await fitPage.keyboard.press('ControlOrMeta+z')
  await fitPage.waitForFunction(
    (text) => document.querySelector('#preview').textContent.includes(text),
    original,
  )
  // A deadline miss (no needsDetail) is "could not fit" with Try again, never the ask.
  plainMiss = true
  const missBox = await fitBullet.locator('.bullet-text').boundingBox()
  await fitPage.mouse.dblclick(missBox.x + 12, missBox.y + 5)
  await fitPage.locator('#selection-fit').click()
  await fitPage.waitForFunction(
    () => document.querySelector('#preview-refine-tools').dataset.fit === 'failed',
  )
  assert.equal(await fitPage.locator('#fit-status').textContent(), 'No rewrite fits this line yet.')
  assert.ok(await fitPage.locator('#fit-retry').isVisible(), 'Try again shows after a plain miss')
  assert.ok(
    await fitPage.locator('#fit-detail').isHidden(),
    'A plain miss does not ask for a detail',
  )
  assert.deepEqual(errors, [])
  await fitContext.close()

  // The bullet "…" menu: Edit, Rewrite with AI, Copy, Duplicate, Hide, then moves and Delete.
  const menuContext = await browser.newContext({
    viewport: { width: 1440, height: 900 },
    reducedMotion: 'reduce',
  })
  await menuContext.grantPermissions(['clipboard-read', 'clipboard-write'], { origin })
  await menuContext.route('**/*', (route) =>
    route.request().method() === 'POST' ? route.abort() : route.continue(),
  )
  const menuPage = await menuContext.newPage()
  menuPage.on('pageerror', (error) => errors.push(error.message))
  await menuPage.goto(`${origin}/resume-builder/?theme=light`)
  await menuPage.locator('#startup-status').waitFor({ state: 'hidden', timeout: 30000 })
  await menuPage.locator('[data-library-open]').first().click()
  const menuJob = menuPage.locator('.entry-editor', {
    has: menuPage.locator('summary', { hasText: 'Harrowgate Partners' }),
  })
  // Open the job and its section; the bullet rows stay closed.
  await menuJob.evaluate((job) => {
    for (
      let item = job.querySelector(':scope > details');
      item;
      item = item.parentElement.closest('details')
    )
      item.open = true
  })
  const row = menuJob.locator('.bullet-editor').first()
  const bulletId = await row.getAttribute('data-draggable-node')
  const bulletText = await menuPage.evaluate(
    (id) =>
      document.querySelector(`#preview [data-draggable-node="${id}"] .bullet-text`).textContent,
    bulletId,
  )
  const actions = row.locator(':scope > .item-actions > [data-action="item-options"]')
  const openMenu = async () => {
    await actions.click()
    const menu = row.locator('.item-action-menu')
    await menu.waitFor({ state: 'visible' })
    return menu
  }
  const items = async (menu) =>
    (await menu.locator('button:visible').allInnerTexts()).map((text) => text.trim())
  const ROW = ['Copy bullet', 'Duplicate bullet', 'Hide bullet', 'Move to another job…']
  assert.equal(await row.evaluate((item) => item.querySelector(':scope > details').open), false)
  assert.deepEqual(await items(await openMenu()), [
    'Edit bullet',
    'Rewrite with AI',
    ...ROW,
    'Move into transaction experience',
    'Delete bullet',
  ])
  await row.locator('.item-action-menu [data-action="copy-bullet"]').click()
  await menuPage.getByText('Bullet copied.').waitFor()
  assert.equal(await menuPage.evaluate(() => navigator.clipboard.readText()), bulletText)
  await (await openMenu()).locator('[data-action="toggle-hidden"]').click()
  await menuPage.waitForFunction(
    (id) =>
      document.querySelector(`.bullet-editor[data-draggable-node="${id}"]`).matches('.is-hidden'),
    bulletId,
  )
  const hiddenMenu = await openMenu()
  assert.equal(
    (await hiddenMenu.locator('[data-action="toggle-hidden"]').innerText()).trim(),
    'Show bullet',
  )
  await hiddenMenu.locator('[data-action="toggle-hidden"]').click()
  await menuPage.waitForFunction(
    (id) =>
      !document.querySelector(`.bullet-editor[data-draggable-node="${id}"]`).matches('.is-hidden'),
    bulletId,
  )
  await (await openMenu()).locator('[data-action="ai-target"]').click()
  await menuPage.locator('#bullet-copilot[open]').waitFor()
  assert.equal(await menuPage.locator('#ai-target').inputValue(), bulletId)
  assert.equal(await menuPage.locator('#proposal-context').textContent(), bulletText)
  await menuPage.keyboard.press('Escape')
  await menuPage.locator('#bullet-copilot[open]').waitFor({ state: 'detached' })
  await row.evaluate((item) => (item.querySelector(':scope > details').open = true))
  const openItems = await items(await openMenu())
  assert.equal(openItems[0], 'Rewrite with AI')
  assert.ok(!openItems.includes('Edit bullet'), 'an open bullet leaves out Edit bullet')
  assert.deepEqual(errors, [])
  await menuContext.close()
  console.log(
    'PASS: Write with AI shows on sections with bullets, lists the right bullets for a job and a section, fails safe, and sends the Coach interview for an empty job. Fit line keeps the line count unless one line fewer is chosen, previews on the paper; Discard changes nothing; Keep is one undoable edit. The bullet menu lists its eight actions and they work.',
  )
} finally {
  await browser.close()
}
