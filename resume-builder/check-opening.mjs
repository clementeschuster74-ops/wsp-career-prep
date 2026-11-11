// Opening and import: examples never default or tailored silently, paste path, Text to review export gate.
// Runs against a fresh browser profile on a workspace whose Resume backend has no AI key.
import assert from 'node:assert/strict'
import { pathToFileURL } from 'node:url'
import { resolve } from 'node:path'
const workspaceOrigin = process.env.WSP_WORKSPACE_ORIGIN
if (!['localhost', '127.0.0.1', '[::1]'].includes(URL.parse(workspaceOrigin ?? '')?.hostname)) {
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
const browser = await chromium.launch({ headless: true })
const pasted = `Jordan Example
New York, NY | jordan.example@example.com | (555) 010-0000

EDUCATION
Example State University, Columbus, Ohio
Bachelor of Science in Finance, May 2027

EXPERIENCE
Sample Partners, New York, NY
Summer Investment Banking Analyst, June 2026 - August 2026
- Built a discounted cash flow model for a consumer client`
try {
  const page = await browser.newPage({ viewport: { width: 1200, height: 850 } })
  const errors = []
  page.on('pageerror', (e) => errors.push(e.message))
  await page.goto(`${workspaceOrigin}/resume-builder/`)
  await page.waitForSelector('#resume-library-dialog[open]')
  assert.equal(await page.locator('.library-default').count(), 0, 'An example is never the default')
  assert.ok((await page.locator('.library-example').count()) > 0, 'Examples are labelled')
  await page.click('#resume-library-jobs')
  assert.equal(
    await page.evaluate(() => document.querySelector('#clone-dialog').open),
    false,
    'Find jobs does not tailor an example',
  )
  await page.click('#resume-library-dropzone')
  assert.equal(
    await page.evaluate(() => document.activeElement.labels?.[0]?.textContent),
    'Paste resume text',
  )
  await page.fill('#paste-resume', pasted)
  await page.keyboard.press('Escape')
  await page.click('#resume-library-dropzone')
  assert.equal(await page.inputValue('#paste-resume'), pasted, 'Closing keeps the pasted draft')
  await page.click('#new-blank')
  await page.waitForFunction(() => !document.querySelector('#new-dialog').open, null, {
    timeout: 95000,
  })
  assert.equal(
    await page.evaluate(() => document.querySelector('#resume-library-dialog').open),
    false,
    'The import opens in the editor',
  )
  const review = await page.evaluate(() =>
    [...document.querySelectorAll('#editor-sections .section-title-input')].some(
      (input) => input.value === 'Text to review',
    ),
  )
  await page.click('#toggle-download')
  await page.waitForTimeout(300)
  assert.equal(
    await page.locator('#download-pdf').isDisabled(),
    review,
    'Text to review blocks export, and only it',
  )
  assert.equal(await page.locator('#download-review').isVisible(), review)
  await page.keyboard.press('Escape')
  await page.click('#resume-picker')
  assert.match(
    await page.locator('[data-library-open]').first().getAttribute('aria-label'),
    /^Continue editing:/,
    'Own resumes sort first',
  )

  // An import whose contact and Experience weren't read (source.unread): no number, a plain reason and a
  // notice on each part. Editing contact clears it; "I've fixed it" clears Experience; the score returns.
  await page.goto(`${workspaceOrigin}/resume-builder/embedded.css`) // Same origin, app closed, so nothing overwrites the flag.
  await page.evaluate(() => {
    const key = 'ai-resume-builder:team-demo:v1',
      library = JSON.parse(localStorage.getItem(key))
    const resume = library.resumes.find((item) => item.id === library.activeResumeId)
    resume.source.unread = [
      'contact',
      resume.sections.find((section) => section.type === 'experience').id,
    ].map((part) => ({ part, reason: 'The columns ran together.' }))
    localStorage.setItem(key, JSON.stringify(library))
  })
  await page.goto(`${workspaceOrigin}/resume-builder/`)
  await page.waitForSelector('#resume-library-dialog[open]')
  await page.locator('[data-library-open]').first().click()
  const score = () => page.locator('#preview-score').getAttribute('aria-label')
  await page.waitForFunction(() => document.querySelectorAll('.unread-notice').length === 2)
  assert.equal(await page.locator('#preview-score .score-gauge').textContent(), '—')
  assert.match(await score(), /not scored\. Couldn’t read your contact details from this file/)
  await page.click('#preview-score') // Review: unread parts are "Not checked", never a red miss.
  const unread = page.locator('#issue-list .check-row[data-tone="needs-review"]', {
    hasText: 'couldn’t be read from your file',
  })
  await unread.first().waitFor({ timeout: 30000 })
  assert.match(await unread.first().textContent(), /It wasn’t checked\. Paste the text instead\./)
  assert.equal(
    await page
      .locator('#issue-list .check-row[data-tone="needs-work"]', {
        hasText: "Couldn't read from your file",
      })
      .count(),
    0,
  )
  await page.goto(`${workspaceOrigin}/resume-builder/`)
  await page.waitForSelector('#resume-library-dialog[open]')
  await page.locator('[data-library-open]').first().click()
  await page.waitForFunction(() => document.querySelectorAll('.unread-notice').length === 2)
  await page
    .locator('.section-editor-row:has(.personal-editor) > details > summary > strong')
    .click() // The title: Rename and "…" sit on the line's end.
  await page.locator('.personal-editor input[data-field="name"]').fill('Jordan Example II')
  assert.equal(await page.locator('.unread-notice').count(), 1, 'Editing contact clears its notice')
  assert.match(await score(), /Couldn’t read your Experience section/)
  await page.locator('.unread-notice button[data-unread-action="fixed"]').click()
  assert.equal(await page.locator('.unread-notice').count(), 0, "I've fixed it clears the notice")
  await page.waitForFunction(
    () => /^\d+$/.test(document.querySelector('#preview-score .score-gauge').textContent),
    null,
    { timeout: 30000 },
  )
  assert.deepEqual(errors, [])
  console.log(
    `PASS: examples stay examples; paste opens in the editor${review ? '; Text to review blocks export' : ''}.`,
  )
} finally {
  await browser.close()
}
