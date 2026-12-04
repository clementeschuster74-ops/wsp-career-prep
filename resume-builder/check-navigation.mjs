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
try {
  const page = await browser.newPage({ viewport: { width: 1200, height: 850 } })
  const errors = []
  page.on('pageerror', (e) => errors.push(e.message))
  const editorFiles = []
  page.on('request', (r) => r.url().includes('/assets/superdoc/') && editorFiles.push(r.url()))
  await page.route('**/navigation-check', (route) =>
    route.fulfill({
      contentType: 'text/html',
      body: `<script>window.messages=[]; addEventListener('message',e=>messages.push(e.data));</script><iframe style="width:100%;height:810px;border:0" src="/resume-builder/" onload="this.contentWindow.postMessage({type:'wsp-resume-navigate',view:'networking',requestId:1},location.origin)"></iframe>`,
    }),
  )
  await page.goto(`${workspaceOrigin}/navigation-check`)
  const frame = page.frameLocator('iframe')
  const reply = async (id, view) => {
    await page.waitForFunction(
      (id) => messages.some((m) => m.type === 'wsp-resume-view' && m.requestId === id),
      id,
    )
    assert.equal(
      await page.evaluate((id) => messages.find((m) => m.requestId === id)?.view, id),
      view,
    )
  }
  const send = async (view, id) =>
    page.evaluate(
      ({ view, id }) =>
        document
          .querySelector('iframe')
          .contentWindow.postMessage(
            { type: 'wsp-resume-navigate', view, requestId: id },
            location.origin,
          ),
      { view, id },
    )
  await reply(1, 'networking')
  assert.equal(
    await page.evaluate(() =>
      messages.some((m) => m.type === 'wsp-resume-view' && m.view === 'resume'),
    ),
    false,
    'No startup resume race',
  )
  assert.equal(await frame.locator('.crm-library-nav').isVisible(), false)
  await send('resume', 2)
  await reply(2, 'resume')
  // Networking closes the library, but no resume is open yet: the document editor's large files
  // are fetched ahead only once one is (embedded.mjs prefetchWhenIdle).
  await page.waitForTimeout(1500)
  assert.deepEqual(editorFiles, [], 'No document editor files under Networking or the library')
  await frame.locator('[data-library-open]').first().click()
  // A paired field whose value half a row would cut takes the whole row (embedded.mjs widenFields).
  // The same fields after Networking and back, where nothing is measured again; one whose value
  // grew meanwhile, unseen, is measured when the editor shows again.
  const fields = frame.locator('#editor-sections .field-grid.two:not(.personal-editor *) > .field')
  const wide = () => fields.evaluateAll((all) => all.map((field) => field.matches('.field-wide')))
  const type = (index, value) =>
    fields.nth(index).evaluate((field, value) => {
      const input = field.querySelector('input')
      const was = input.value
      input.value = value
      input.dispatchEvent(new Event('input', { bubbles: true }))
      return was
    }, value)
  await frame.locator('#editor-sections').waitFor()
  const wideBefore = await wide()
  const narrow = wideBefore.indexOf(false)
  assert.ok(wideBefore.includes(true) && narrow >= 0, 'Some paired fields are wide, some are not')
  await send('networking', 40)
  await reply(40, 'networking')
  const was = await type(narrow, 'A value far too long for half a row of the editor to hold')
  await send('resume', 41)
  await reply(41, 'resume')
  await page.waitForFunction(
    (index) =>
      document
        .querySelector('iframe')
        .contentDocument.querySelectorAll(
          '#editor-sections .field-grid.two:not(.personal-editor *) > .field',
        )
        [index].matches('.field-wide'),
    narrow,
  )
  assert.deepEqual(await wide(), wideBefore.with(narrow, true), 'Only the grown field changed')
  await type(narrow, was)
  await page.waitForFunction(
    (index) =>
      !document
        .querySelector('iframe')
        .contentDocument.querySelectorAll(
          '#editor-sections .field-grid.two:not(.personal-editor *) > .field',
        )
        [index].matches('.field-wide'),
    narrow,
  )
  assert.deepEqual(await wide(), wideBefore, 'And back as they were')
  await frame.locator('#preview-edit').click()
  await frame.locator('#docs-host .superdoc-page').first().waitFor({ timeout: 60000 })
  await frame.locator('#docs-loading').waitFor({ state: 'hidden', timeout: 60000 })
  await frame
    .locator('#docs-host .superdoc-page')
    .getByText('Avery Lin', { exact: false })
    .first()
    .click()
  await page.keyboard.press('ControlOrMeta+Home')
  await page.keyboard.type('Navigation QA ')
  await frame
    .locator('#docs-host')
    .evaluate((el) => (window.retainedDocument = el.firstElementChild))
  const activeBefore = await frame
    .locator('body')
    .evaluate(
      () => JSON.parse(localStorage.getItem('ai-resume-builder:team-demo:v1')).activeResumeId,
    )
  await send('networking', 3)
  await reply(3, 'networking')
  assert.equal(await frame.locator('#docs-workspace').isVisible(), false)
  await send('resume', 4)
  await reply(4, 'resume')
  assert.equal(await frame.locator('#docs-workspace').isVisible(), true)
  assert.equal(
    await frame
      .locator('#docs-host')
      .evaluate((el) => el.firstElementChild === window.retainedDocument),
    true,
    'Native editor instance retained',
  )
  assert.ok((await frame.locator('#docs-host').innerText()).includes('Navigation QA'))
  assert.equal(await frame.locator('#resume-library-dialog').isVisible(), false)
  assert.equal(
    await frame
      .locator('body')
      .evaluate(
        () => JSON.parse(localStorage.getItem('ai-resume-builder:team-demo:v1')).activeResumeId,
      ),
    activeBefore,
  )
  await send('networking', 5)
  await send('resume', 6)
  await reply(6, 'resume')
  await send('networking', 7)
  await reply(7, 'networking')
  await frame
    .getByRole('button', { name: 'Add contact', exact: true })
    .filter({ visible: true })
    .click()
  await frame.locator('#crm-dialog input[name="name"]').fill('Unsaved synthetic contact')
  await send('resume', 8)
  await reply(8, 'networking')
  assert.equal(
    await frame.locator('#crm-dialog input[name="name"]').inputValue(),
    'Unsaved synthetic contact',
  )
  assert.equal(await frame.locator('#crm-dialog').isVisible(), true)
  assert.deepEqual(errors, [])
  console.log(
    'PASS: early Networking navigation, request IDs/latest intent, hidden duplicate tabs, native editor identity and immediate edit retained, wide fields kept and measured again after Networking, open CRM draft blocks navigation without loss. Isolated storage.',
  )
} finally {
  await browser.close()
}
