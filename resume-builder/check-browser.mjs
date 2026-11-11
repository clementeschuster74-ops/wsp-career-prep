import assert from 'node:assert/strict'
import { pathToFileURL } from 'node:url'
import { resolve } from 'node:path'
import { readFile } from 'node:fs/promises'
import { execFileSync } from 'node:child_process'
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
  const viewport = {
    width: Number(process.env.WSP_VIEWPORT_WIDTH || 1170),
    height: Number(process.env.WSP_VIEWPORT_HEIGHT || 850),
  }
  const context = await browser.newContext({ viewport })
  const page = await context.newPage()
  const errors = []
  page.on('pageerror', (error) => errors.push(error.message))
  await page.goto(pathToFileURL(resolve('WSP Interview Prep.html')).href + '#/resume-builder')
  await page.getByText('Double-click', { exact: false }).waitFor()
  assert.equal(
    await page.locator('iframe[title="Resume Builder workspace"]').count(),
    0,
    'File entry explains the protected workspace immediately',
  )
  await page.goto(`${workspaceOrigin}/resume-builder/`)
  await page.locator('#startup-status').waitFor({ state: 'hidden', timeout: 30000 })
  assert.equal(await page.locator('[data-library-open]').count(), 20)
  await page.screenshot({ path: '/tmp/wsp-resume-library.png' })
  await page.locator('[data-library-open]').first().click()
  await page
    .locator('#editor-sections > article > details')
    .first()
    .locator(':scope > summary > strong')
    .click()
  await page
    .getByRole('textbox', { name: 'Full name', exact: true })
    .fill('Synthetic Integration Check')
  await page.getByRole('textbox', { name: 'Email', exact: true }).focus()
  await page.waitForFunction(() => document.querySelector('#save-state').textContent === 'Saved')
  await page.reload()
  await page.locator('#startup-status').waitFor({ state: 'hidden' })
  const saved = await page.evaluate(() =>
    JSON.parse(localStorage.getItem('ai-resume-builder:team-demo:v1')),
  )
  const resume = saved.resumes.find((item) => item.id === saved.activeResumeId)
  assert.equal(resume.sections[0].entries[0].name, 'Synthetic Integration Check')
  await page.locator('[data-library-open]').first().click()
  await page.screenshot({ path: '/tmp/wsp-resume-editor.png' })
  for (const format of ['pdf', 'docx']) {
    await page.getByRole('button', { name: 'Open download formats', exact: true }).click()
    const pendingDownload = page.waitForEvent('download', { timeout: 60000 })
    await page
      .getByRole('button', { name: `Download ${format.toUpperCase()}`, exact: true })
      .click()
    const downloaded = await pendingDownload
    assert.equal(await downloaded.failure(), null)
    const downloadedBytes = await readFile(await downloaded.path())
    assert.equal(
      downloadedBytes.subarray(0, 2).toString(),
      format === 'pdf' ? '%P' : 'PK',
      'UI download signature',
    )
    const response = await context.request.post(`${workspaceOrigin}/api/${format}`, {
      data: { resume },
    })
    assert.equal(response.status(), 200, `${format} export`)
    const bytes = await response.body()
    assert.equal(bytes.subarray(0, 2).toString(), format === 'pdf' ? '%P' : 'PK')
    if (format === 'docx') {
      const imported = await context.request.post(`${workspaceOrigin}/api/import`, {
        data: {
          filename: 'synthetic.docx',
          mime: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
          contentBase64: bytes.toString('base64'),
        },
      })
      assert.equal(imported.status(), 200, 'DOCX import')
      assert.ok((await imported.json()).resume)
    }
  }
  await page.locator('#preview-edit').click()
  await page
    .locator('#docs-host .superdoc-page')
    .first()
    .waitFor({ state: 'visible', timeout: 60000 })
  await page.locator('#docs-loading').waitFor({ state: 'hidden', timeout: 60000 })
  assert.equal(
    await page
      .locator('#docs-host .superdoc-page')
      .first()
      .evaluate((element) => getComputedStyle(element).backgroundColor),
    'rgb(255, 255, 255)',
  )
  assert.equal(
    await page
      .locator('.resume-library-back-icon')
      .evaluate((element) => getComputedStyle(element).filter),
    'none',
  )
  assert.ok((await page.locator('#docs-host').innerText()).includes('Synthetic Integration Check'))
  await page.screenshot({ path: '/tmp/wsp-resume-docs.png' })
  assert.equal(await page.evaluate(() => document.documentElement.scrollWidth > innerWidth), false)
  assert.deepEqual(errors, [])
  const nativeExports = {}
  for (const format of ['docx', 'pdf']) {
    await page.getByRole('button', { name: 'Open download formats', exact: true }).click()
    const download = page.waitForEvent('download', { timeout: 60000 })
    await page
      .getByRole('button', { name: `Download ${format.toUpperCase()}`, exact: true })
      .click()
    const file = await download
    assert.equal(await file.failure(), null, `Native ${format} UI export`)
    nativeExports[format] = (await readFile(await file.path())).toString('base64')
  }
  const verifyContent = `import sys,json,base64,io,re
from docx import Document
import pdfplumber
data=json.load(sys.stdin)
paragraphs=[p.text for p in Document(io.BytesIO(base64.b64decode(data["docx"]))).paragraphs if p.text.strip()]
with pdfplumber.open(io.BytesIO(base64.b64decode(data["pdf"]))) as pdf: text=" ".join(p.extract_text() or "" for p in pdf.pages)
normalize=lambda s:re.sub(r"[^a-z0-9]","",s.lower())
assert "Synthetic Integration Check" in " ".join(paragraphs)
assert all(normalize(p) in normalize(text) for p in paragraphs), "Native PDF lost document content"
print("PASS: live native UI PDF/DOCX retain every paragraph, including the saved edit.")`
  process.stdout.write(
    execFileSync(
      process.env.RESUME_PYTHON ||
        resolve(import.meta.dirname, '../.workspace-runtime/python/bin/python'),
      ['-c', verifyContent],
      { input: JSON.stringify(nativeExports) },
    ),
  )
  const importedNative = await context.request.post(`${workspaceOrigin}/api/import`, {
    data: {
      filename: 'synthetic-native.docx',
      mime: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      contentBase64: nativeExports.docx,
    },
  })
  assert.equal(importedNative.status(), 200, 'Native DOCX reimport')
  const shell = await context.newPage()
  shell.on('pageerror', (error) => errors.push(error.message))
  await shell.goto(`${workspaceOrigin}/WSP%20Interview%20Prep.html#/resume-builder`)
  const embedded = shell.frameLocator('iframe[title="Resume Builder workspace"]')
  await embedded.locator('#startup-status').waitFor({ state: 'hidden' })
  await embedded.locator('[data-library-open]').first().click()
  await embedded
    .locator('#docs-host .superdoc-page')
    .first()
    .waitFor({ state: 'visible', timeout: 60000 })
  const documentBefore = await embedded.locator('#docs-host').innerText()
  assert.ok(documentBefore.includes('Synthetic Integration Check'))
  if (await shell.getByRole('button', { name: /^(Menu|Expand sidebar)$/ }).isVisible())
    await shell.getByRole('button', { name: /^(Menu|Expand sidebar)$/ }).click()
  await shell.getByRole('button', { name: 'Progress', exact: true }).click()
  await shell.locator('.report-title').waitFor()
  if (await shell.getByRole('button', { name: /^(Menu|Expand sidebar)$/ }).isVisible())
    await shell.getByRole('button', { name: /^(Menu|Expand sidebar)$/ }).click()
  await shell.getByRole('button', { name: 'Resume Builder', exact: true }).click()
  await embedded.locator('#docs-host .superdoc-page').first().waitFor({ state: 'visible' })
  assert.equal(
    await embedded.locator('#docs-host').innerText(),
    documentBefore,
    'Native document retained after sidebar navigation',
  )
  assert.ok((await embedded.locator('#docs-host .superdoc-page').first().boundingBox()).width > 300)
  assert.deepEqual(errors, [])
  console.log(
    'PASS: compiled combined HTML retains the open native document across Progress and Resume Builder navigation.',
  )
  console.log(
    `PASS: 20 demos, field edit/save/reload, actual PDF/DOCX exports, DOCX import, native document runtime and no page errors at ${viewport.width}×${viewport.height}. Isolated browser storage discarded.`,
  )
} finally {
  await browser.close()
}
