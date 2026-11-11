// The full-document print/Coach path renders only this app in disposable Chromium.
import { openRenderer } from './chromium-renderer.mjs';
import { createHash } from 'node:crypto';

// A fixed limit retrying cannot fix: docs_service maps its code to a plain cause.
class Refusal extends Error {}

const chunks = [];
for await (const chunk of process.stdin) chunks.push(chunk);
const input = JSON.parse(Buffer.concat(chunks).toString());
if (!Number.isInteger(input.port) || input.port < 1 || input.port > 65535 || typeof input.data !== 'string') throw new Error('Invalid document render request.');
const origin = `http://127.0.0.1:${input.port}`;
const page = await openRenderer(origin, { width: 1400, height: 1000 }, { allowData: true });
try {
  await page.goto(`${origin}/docs-render.html`);
  await page.waitFor(() => typeof window.renderDocument === 'function');
  let inspection = await page.evaluate(data => window.renderDocument(data), input.data);
  if (input.edits?.length) {
    await page.evaluate(async edits => {
      const { revision } = await window.documentRenderer.inspect();
      const receipt = await window.documentRenderer.applyEdits({ revision, edits });
      if (receipt?.success === false) throw new Error('The document rejected the proposed changes.');
    }, input.edits);
    inspection = await page.evaluate(() => window.documentRenderer.inspect());
  }
  await page.waitFor(() => document.querySelector('.superdoc-page'));
  const dimensions = await page.evaluate(() => [...document.querySelectorAll('.superdoc-page')].map(node => ({ width: node.offsetWidth, height: node.offsetHeight })));
  const totalHeight = dimensions.reduce((sum, size) => sum + size.height + 32, 0);
  // ponytail: one viewport materializes up to 20 resume pages; a paged capture
  // pipeline is needed for longer documents, which are retained without truncation.
  if (!dimensions.length || dimensions.some(size => size.width < 100 || size.height < 100)) throw new Error('The document pages did not render.');
  if (dimensions.length > 20 || totalHeight > 30000) throw new Refusal('PAGE_LIMIT');
  if (dimensions.some(size => size.width !== dimensions[0].width || size.height !== dimensions[0].height)) throw new Refusal('MIXED_PAGE_SIZES');
  await page.setViewport({ width: Math.ceil(Math.max(...dimensions.map(size => size.width)) + 200), height: Math.ceil(totalHeight + 100) });
  await page.evaluate(async () => { await document.fonts.ready; await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))); });
  await page.waitFor(() => [...document.querySelectorAll('.superdoc-page')].every(node => node.querySelector('[data-page-paint-root]') || node.childElementCount > 0));
  const { width, height } = dimensions[0];
  await page.addStyle(`
    @page { size: ${width}px ${height}px; margin: 0; }
    html, body, #document-host { margin:0!important; padding:0!important; overflow:visible!important; height:auto!important; background:white!important; }
    [data-v2-paint-wrapper] { gap:0!important; display:block!important; transform:none!important; width:${width}px!important; margin:0!important; }
    .superdoc-page { margin:0!important; box-shadow:none!important; outline:none!important; break-after:page!important; break-inside:avoid!important; }
    .superdoc-page:last-child { break-after:auto!important; page-break-after:auto!important; }
    [data-v2-overlay-root], .superdoc-selection, .superdoc-caret { visibility:hidden!important; }
  `);
  const documentHash = createHash('sha256').update(Buffer.from(input.data, 'base64')).digest('hex');
  const result = { documentHash, revision: input.revision, pageCount: dimensions.length, width, height, inspection };
  if (input.image) {
    const image = await page.screenshot('[data-v2-paint-wrapper]');
    if (image.length > 3_000_000) throw new Refusal('IMAGE_TOO_LARGE');
    result.image = `data:image/png;base64,${image.toString('base64')}`;
  }
  if (input.pdf) result.pdf = (await page.pdf()).toString('base64');
  process.stdout.write(JSON.stringify(result));
} catch (error) {
  if (!(error instanceof Refusal)) throw error;
  process.stdout.write(JSON.stringify({ error: error.message }));
  process.exitCode = 1;
} finally { await page.close(); }
