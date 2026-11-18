// Full last lines in the real preview: a justified bullet whose natural last line ends within the policy's
// stretchGapPt is drawn flush (its last glyph on the margin), one further short is not, and the measured natural
// numbers are the same with and without the mark. Runs against a workspace (WSP_WORKSPACE_ORIGIN) and posts nothing.
import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import { pathToFileURL } from 'node:url'
import { resolve } from 'node:path'
import { STORAGE_KEY } from './app/state.mjs'

const source =
  process.env.WSP_RESUME_SOURCE || resolve(import.meta.dirname, '../.workspace-runtime/resume')
const origin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18898'
const { chromium } = await import(
  pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs'))
)
const library = JSON.parse(
  await readFile(resolve(source, 'assets/test-resumes/demo-library.json'), 'utf8'),
)
const resume = library.resumes.find((item) => item.id === library.activeResumeId)
const bullets = []
const walk = (node) => {
  if (Array.isArray(node)) node.forEach(walk)
  else if (node && typeof node === 'object') {
    if (node.type === 'bullet' && !node.hidden) bullets.push(node)
    Object.values(node).forEach(walk)
  }
}
walk(resume.sections)
// One-line bullets in the example's own design: about 8 pt and about 23 pt short of the margin in the PDF.
const base =
  'Built a three statement model and discounted cash flow analysis for a middle market industrial manufacturer'
const [near, far, tabbed] = bullets
Object.assign(near, { text: `${base} on deadline` })
Object.assign(far, { text: `${base} by hand` })
// A tab makes a bullet unmeasurable, as in the PDF: it is never marked, even near the margin.
Object.assign(tabbed, { text: `${base}\ton deadline` })
for (const bullet of [near, far, tabbed]) delete bullet.formatting

const browser = await chromium.launch({ headless: true })
try {
  const context = await browser.newContext({
    viewport: { width: 1440, height: 900 },
    reducedMotion: 'reduce',
  })
  await context.route('**/*', (route) =>
    route.request().method() === 'POST' ? route.abort() : route.continue(),
  )
  await context.addInitScript(
    ({ key, resume }) =>
      localStorage.setItem(
        key,
        JSON.stringify({
          schemaVersion: 1,
          activeResumeId: resume.id,
          resumes: [resume],
          revisions: { [resume.id]: [] },
        }),
      ),
    { key: STORAGE_KEY, resume },
  )
  const page = await context.newPage()
  const errors = []
  page.on('pageerror', (error) => errors.push(error.message))
  await page.goto(`${origin}/resume-builder/?theme=light`)
  await page.locator('#startup-status').waitFor({ state: 'hidden', timeout: 30000 })
  await page.locator('[data-library-open]').first().click()
  await page.locator('#workspace-tab-preview').click()
  await page.evaluate(() => {
    const zoom = document.querySelector('#preview-zoom')
    zoom.value = '1'
    zoom.dispatchEvent(new Event('change', { bubbles: true }))
  })
  await page.evaluate(() => document.fonts.ready)
  await page.waitForFunction(() => document.querySelector('#preview .bullet-text[data-full-line]'))
  const measured = await page.evaluate(
    async ({ ids }) => {
      const { measureBulletLayout, marginFits } = await import('/resume-builder/bullet-layout.mjs')
      const policy = (await (await fetch('/api/bootstrap')).json()).marginPolicy
      return {
        policy,
        bullets: ids.map((id) => {
          const text = document.querySelector(`#preview .bullet-text[data-node-id="${id}"]`)
          const marked = text.hasAttribute('data-full-line')
          const layout = measureBulletLayout(text)
          text.removeAttribute('data-full-line')
          const bare = measureBulletLayout(text)
          text.toggleAttribute('data-full-line', marked)
          // The drawn edge on its own: the last glyph's right side against the content box, in points.
          const node = [...text.childNodes].filter((item) => item.nodeType === 3).at(-1)
          const range = document.createRange()
          range.setStart(node, node.data.trimEnd().length - 1)
          range.setEnd(node, node.data.trimEnd().length)
          const box = text.getBoundingClientRect()
          const scale = box.width / text.offsetWidth
          const styles = getComputedStyle(text)
          const contentRight = box.right - parseFloat(styles.paddingRight) * scale
          const edge = ((contentRight - range.getBoundingClientRect().right) / scale) * 0.75
          return { marked, layout, bare, edge, fits: marginFits(layout, 1, policy) }
        }),
      }
    },
    { ids: [near.id, far.id] },
  )
  const [flush, short] = measured.bullets
  assert.equal(measured.policy.stretchGapPt, 18, 'the engine serves the full-line policy')
  for (const item of measured.bullets) {
    assert.equal(item.layout.lines, 1, 'each test bullet is one line')
    for (const key of ['lines', 'availableWidthPt', 'lastLineAdvancePt', 'lastLineGapPt'])
      assert.equal(item.layout[key], item.bare[key], `natural ${key} is the same with the mark`)
  }
  assert.ok(
    flush.bare.lastLineGapPt > measured.policy.maxGapPt &&
      flush.bare.lastLineGapPt < measured.policy.stretchGapPt,
    `near bullet natural gap ${flush.bare.lastLineGapPt}`,
  )
  assert.ok(flush.marked && flush.layout.stretched === true, 'the near-full line is marked')
  assert.ok(
    Math.abs(flush.edge) <= 0.05,
    `the near-full line ends on the margin (${flush.edge} pt)`,
  )
  assert.ok(flush.fits, 'the flush bullet passes marginFits')
  assert.ok(
    short.bare.lastLineGapPt > measured.policy.stretchGapPt,
    `far bullet natural gap ${short.bare.lastLineGapPt}`,
  )
  assert.ok(!short.marked && short.layout.stretched === false, 'the short line is not marked')
  assert.ok(
    Math.abs(short.edge - short.bare.lastLineGapPt) < 0.05,
    `the short line keeps its gap (${short.edge} pt)`,
  )
  const tab = await page.evaluate(async (id) => {
    const { measureBulletLayout } = await import('/resume-builder/bullet-layout.mjs')
    const text = document.querySelector(`#preview .bullet-text[data-node-id="${id}"]`)
    return {
      tab: text.textContent.includes('\t'),
      marked: text.hasAttribute('data-full-line'),
      measurable: measureBulletLayout(text).measurable,
    }
  }, tabbed.id)
  assert.deepEqual(
    tab,
    { tab: true, marked: false, measurable: false },
    'a bullet with a tab is not marked',
  )
  assert.deepEqual(errors, [])
  console.log(
    `full line ok: ${flush.bare.lastLineGapPt} pt drawn flush (edge ${flush.edge.toFixed(3)} pt), ${short.bare.lastLineGapPt} pt left as is`,
  )
} finally {
  await browser.close()
}
