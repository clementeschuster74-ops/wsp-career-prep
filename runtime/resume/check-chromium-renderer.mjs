// Catch output/geometry loss and cross-origin access in the lightweight driver.
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { once } from 'node:events';
import { openRenderer } from './chromium-renderer.mjs';

assert(process.memoryUsage().rss < 80 * 1024 * 1024, 'Loading a render driver must leave room for the document, not import the entire Playwright server');
let foreignHits = 0;
const foreign = createServer((req, res) => { foreignHits++; res.end('forbidden'); }).listen(0, '127.0.0.1');
await once(foreign, 'listening');
const forbidden = `http://127.0.0.1:${foreign.address().port}`;
const server = createServer((req, res) => {
  if (req.headers.host !== `127.0.0.1:${server.address().port}`) { res.writeHead(403); res.end(); return; }
  res.setHeader('Content-Type', req.url.endsWith('worker.js') ? 'text/javascript' : 'text/html');
  res.end(req.url.endsWith('worker.js') ? `fetch('${forbidden}/worker').then(r=>postMessage(r.ok?'unexpected':'blocked')).catch(()=>postMessage('blocked'));` :
    `<style>body{margin:0}.paper{width:816px;height:1056px}h1{margin:0}</style><div class="paper"><h1>Faithful document</h1><p>Final paragraph retained.</p><img src="${forbidden}/image"></div><script>new Worker('/worker.js').onmessage=e=>window.workerResult=e.data</script>`);
}).listen(0, '127.0.0.1');
await once(server, 'listening');
const origin = `http://127.0.0.1:${server.address().port}`;
let page;
try {
  page = await openRenderer(origin, { width: 1400, height: 1400 });
  await page.goto(origin + '/');
  await page.waitFor(() => window.workerResult);
  assert.equal(await page.evaluate(() => window.workerResult), 'blocked');
  assert.equal(foreignHits, 0, 'Both page and worker network access must remain origin-bound');
  const image = await page.screenshot('.paper');
  assert.equal(image.readUInt32BE(16), 816);
  assert.equal(image.readUInt32BE(20), 1056);
  assert((await page.pdf()).subarray(0, 5).equals(Buffer.from('%PDF-')));
  assert.equal(await page.evaluate(() => document.querySelector('.paper').textContent), 'Faithful documentFinal paragraph retained.');
} finally {
  if (page) await page.close();
  await Promise.all([new Promise(resolve => server.close(resolve)), new Promise(resolve => foreign.close(resolve))]);
}
console.log('Lightweight Chromium: complete PDF/PNG geometry and page/worker origin isolation passed.');
