import assert from 'node:assert/strict'
import { pathToFileURL } from 'node:url'
import { resolve } from 'node:path'
// Write with AI on a job or a section (app.js via scripts/resume-app.patch): experience sections show
// the button when AI is on; the dialog lists the visible bullets with text in page order (grouped by
// job in a section) and focuses its title; a failed rewrite reads "This one didn’t work." with Use
// disabled; Cancel returns focus; a hidden section only toasts; a job with no written bullet sends the
// Coach interview at once.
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
  console.log(
    'PASS: Write with AI shows on sections with bullets, lists the right bullets for a job and a section, fails safe, and sends the Coach interview for an empty job.',
  )
} finally {
  await browser.close()
}
