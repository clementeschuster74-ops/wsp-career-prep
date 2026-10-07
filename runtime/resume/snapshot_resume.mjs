// Render only this app in an isolated browser; never attach to a user's browser.
import { chromium } from 'playwright';
import { STORAGE_KEY } from './state.mjs';

const chunks = [];
for await (const chunk of process.stdin) chunks.push(chunk);
const { resume, port } = JSON.parse(Buffer.concat(chunks).toString());
if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error('Invalid local port');
const origin = `http://127.0.0.1:${port}`;
const browser = await chromium.launch({ headless: true, args: ['--in-process-gpu', '--js-flags=--max-old-space-size=96 --max-semi-space-size=4'] });
try {
  const page = await browser.newPage({ viewport: { width: 1400, height: 1400 }, deviceScaleFactor: 1 });
  page.setDefaultTimeout(15000);
  await page.route('**/*', route => new URL(route.request().url()).origin === origin ? route.continue() : route.abort());
  await page.addInitScript(({ key, resume }) => localStorage.setItem(key, JSON.stringify({
    schemaVersion: 1, activeResumeId: resume.id, resumes: [resume], revisions: { [resume.id]: [] },
  })), { key: STORAGE_KEY, resume });
  await page.goto(origin);
  await page.locator('#resume-library-dialog[open]').press('Escape');
  await page.locator('#workspace-tab-preview').click();
  await page.locator('#preview-zoom').selectOption('1');
  await page.evaluate(() => document.fonts.ready);
  await page.waitForFunction(() => document.querySelector('#save-state').textContent === 'Saved');
  // Strip editor diagnostics only. Paper geometry, fonts and content stay in the app CSS.
  await page.addStyleTag({ content: '#preview,#preview *{outline:none!important;box-shadow:none!important}#preview .is-overflowing{background:transparent!important}' });
  const result = await page.locator('#preview').evaluate(async el => {
    const { measureBulletLayout } = await import("/bullet-layout.mjs");
    const boundary = el.getBoundingClientRect().bottom - parseFloat(getComputedStyle(el).paddingBottom);
    const blocks = [...el.querySelectorAll('[data-block-id]')];
    return {
      width: el.offsetWidth, height: el.offsetHeight,
      firstOverflowNodeId: el.querySelector('.is-overflowing')?.dataset.blockId || null,
      overflowPx: Math.max(0, ...blocks.map(block => block.getBoundingClientRect().bottom - boundary)),
      horizontalOverflowIds: blocks.filter(block => block.scrollWidth > block.clientWidth + 1).map(block => block.dataset.blockId),
      horizontalOverflowPx: Object.fromEntries(blocks.filter(block => block.scrollWidth > block.clientWidth + 1).map(block => [block.dataset.blockId, block.scrollWidth - block.clientWidth])),
      bullets: Object.fromEntries([...el.querySelectorAll('.bullet-text')].map(text => [text.dataset.nodeId, {
        lines: text.classList.contains('is-line-guide') ? 1 : text.textContent.trim() ? Math.max(1, Math.round(text.offsetHeight / parseFloat(getComputedStyle(text).lineHeight))) : 0,
        horizontal: text.scrollWidth > text.clientWidth + 1,
        margin: measureBulletLayout(text),
      }])),
    };
  });
  const bytes = await page.locator('#preview').screenshot({ type: 'png', animations: 'disabled' });
  if (bytes.length > 3_000_000) throw new Error('Preview exceeds image limit');
  process.stdout.write(JSON.stringify({ ...result, image: 'data:image/png;base64,' + bytes.toString('base64') }));
} finally {
  await browser.close();
}
