import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { once } from 'node:events';
import { loadPublicationCatalog, parsePublication } from './publication-catalog.mjs';
import { createBookApiHandler } from './book-api.mjs';
import { bookKnowledgeAuthority, retrieveBookKnowledge } from '../src/features/books/bookKnowledgeRuntime.js';

const [html, canonical] = await Promise.all([
  readFile(new URL('../../../coach/index.html', import.meta.url), 'utf8'),
  readFile(new URL('../src/data/bookKnowledge.generated.json', import.meta.url)),
]);
const hash = value => createHash('sha256').update(value).digest('hex');
const { catalog, knowledge } = await loadPublicationCatalog();
assert.equal(catalog.length, 2);
assert.equal(catalog.reduce((sum, entry) => sum + entry.pages.length, 0), 366);
assert.throws(() => parsePublication(html + ' ', hash(html), canonical), /SHA256/);
assert.throws(() => parsePublication(html, hash(html), Buffer.from('{}')), /knowledge hash/);
// Rehash the tampered outer document to ensure inner contracts independently reject it.
const changedPdf = html.replace('"base64":"JVBER', '"base64":"AVBER');
assert.notEqual(changedPdf, html);
assert.throws(() => parsePublication(changedPdf, hash(changedPdf), canonical));
const citation = catalog[0].citations[0];
const changedCitation = html.replace(JSON.stringify(citation.location.digest), JSON.stringify('sha256:' + '0'.repeat(64)));
assert.notEqual(changedCitation, html);
assert.throws(() => parsePublication(changedCitation, hash(changedCitation), canonical), /citation digest/);
const duplicate = html + '\nglobalThis.__WSP_EMBEDDED_BOOKS__ = Object.freeze({});';
assert.throws(() => parsePublication(duplicate, hash(duplicate), canonical), /duplicated/);

const knowledgeIds = new Set([...knowledge.citationOrder.blue, ...knowledge.citationOrder.red]);
const retrieval = retrieveBookKnowledge(knowledge, {
  query: 'discounted cash flow terminal value', scope: 'both', activeBookId: null, selectedPages: [],
  citations: catalog.flatMap(entry => entry.citations).filter(citation => knowledgeIds.has(citation.id))
    .map(({ id, location }) => ({ citationId: id, location })),
});
assert(retrieval && !retrieval.noMatch && retrieval.passages.length, 'Real Book knowledge retrieval should resolve');
const handler = createBookApiHandler({ catalog, knowledgeAuthority: bookKnowledgeAuthority(knowledge) });
const server = createServer((request, response) => {
  handler(request, response).catch(() => { response.writeHead(500); response.end(); });
});
server.listen(0, '127.0.0.1');
await once(server, 'listening');
const origin = `http://127.0.0.1:${server.address().port}`;
try {
  const listing = await fetch(`${origin}/api/books`);
  assert.equal(listing.status, 200);
  assert.equal((await listing.json()).books.length, 2);
  for (const entry of catalog) {
    const path = `${origin}/api/books/${entry.manifest.bookId}/${entry.manifest.revision}`;
    const pdf = await fetch(`${path}/pdf`);
    assert.equal(pdf.status, 200);
    assert.equal(`sha256:${hash(Buffer.from(await pdf.arrayBuffer()))}`, entry.manifest.revision);
    const location = entry.citations[0].location;
    const selection = { page: location.page, startOffset: location.startOffset, endOffset: location.endOffset, selectedText: location.excerpt };
    const response = await fetch(`${path}/resolve-selection`, {
      method: 'POST', headers: { 'Content-Type': 'application/json', Origin: origin, 'Sec-Fetch-Site': 'same-origin' }, body: JSON.stringify(selection),
    });
    assert.equal(response.status, 200, `${entry.manifest.bookId} real excerpt selection`);
    assert((await response.json()).citationIds.includes(entry.citations[0].id));
    const foreign = await fetch(`${path}/resolve-selection`, {
      method: 'POST', headers: { 'Content-Type': 'application/json', Origin: 'https://foreign.example', 'Sec-Fetch-Site': 'cross-site' }, body: JSON.stringify(selection),
    });
    assert.equal(foreign.status, 400);
  }
  console.log('Publication integrity, both Book PDFs/selections, knowledge retrieval, and origin rejection passed. No provider calls.');
} finally {
  server.closeAllConnections();
  await new Promise(resolve => server.close(resolve));
}
