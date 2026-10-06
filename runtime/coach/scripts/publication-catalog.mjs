import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { deepFreezeBookKnowledge, validateBookKnowledgePayload } from '../src/features/books/bookKnowledgeRuntime.js';
import { sanitizePublicationValue } from './publication-text.mjs';

const approvedKnowledgeHash = 'a77ae225fda8c6d8c2a06f4fac27487124d873ad17ad02b6c6f1d16084f0e3ac';
const approvedKnowledgeRevision = 'sha256:0e1f0ba30a1fa1632336c3952a9751640dbc321300c980d26adde0eed001669c';
const hash = value => createHash('sha256').update(value).digest('hex');
const digest = value => `sha256:${hash(value)}`;
const revision = /^sha256:[a-f0-9]{64}$/;
const knowledgePrefix = 'globalThis.__WSP_BOOK_KNOWLEDGE__ = ((value) => { const freeze = (entry) => { if (entry && typeof entry === "object" && !Object.isFrozen(entry)) { for (const nested of Object.values(entry)) freeze(nested); Object.freeze(entry); } return entry; }; return freeze(value); })(';

function exact(value, keys, label) {
  assert(value && typeof value === 'object' && !Array.isArray(value), `${label} must be an object`);
  assert.deepEqual(Object.keys(value).sort(), [...keys].sort(), `${label} fields changed`);
}

// Parse only the builder's three known JSON assignments. No script is evaluated.
function assignment(html, prefix) {
  assert.equal(html.split(prefix).length, 2, 'Publication assignment missing or duplicated');
  const start = html.indexOf(prefix) + prefix.length;
  assert.equal(html[start], '{', 'Publication assignment must contain JSON');
  let depth = 0, quoted = false, escaped = false;
  for (let index = start; index < html.length; index++) {
    const character = html[index];
    if (quoted) {
      if (escaped) escaped = false;
      else if (character === '\\') escaped = true;
      else if (character === '"') quoted = false;
    } else if (character === '"') quoted = true;
    else if (character === '{') depth++;
    else if (character === '}' && --depth === 0) {
      assert.equal(html.slice(index + 1, index + 3), ');', 'Unexpected publication assignment suffix');
      return JSON.parse(html.slice(start, index + 1));
    }
  }
  throw new Error('Unterminated publication JSON');
}

export function parsePublication(html, expectedHash, canonicalKnowledge) {
  assert.match(expectedHash, /^[a-f0-9]{64}$/);
  assert.equal(hash(html), expectedHash, 'Coach publication SHA256 changed; reconcile provenance');
  assert.equal(hash(canonicalKnowledge), approvedKnowledgeHash, 'Canonical knowledge hash changed');
  const books = assignment(html, 'globalThis.__WSP_EMBEDDED_BOOKS__ = Object.freeze(');
  const packs = assignment(html, 'globalThis.__WSP_EMBEDDED_BOOK_PACKS__ = Object.freeze(');
  const knowledge = assignment(html, knowledgePrefix);
  exact(books, ['blue', 'red'], 'Published books');
  exact(packs, ['blue', 'red'], 'Published packs');
  assert(validateBookKnowledgePayload(knowledge), 'Invalid published knowledge');
  assert.equal(knowledge.indexRevision, approvedKnowledgeRevision, 'Knowledge authority changed');
  assert.deepEqual(knowledge, sanitizePublicationValue(JSON.parse(canonicalKnowledge)), 'Published knowledge differs from approved source');
  const catalog = ['blue', 'red'].map(id => {
    const book = books[id], pack = packs[id];
    exact(book, ['schemaVersion', 'id', 'name', 'size', 'revision', 'base64'], `${id} PDF`);
    exact(pack, ['schemaVersion', 'manifest', 'pages', 'citations'], `${id} pack`);
    const { manifest, pages, citations } = pack;
    exact(manifest, ['schemaVersion', 'bookId', 'title', 'revision', 'corpusRevision', 'byteLength', 'pageCount', 'preparedAt'], `${id} manifest`);
    assert.equal(book.schemaVersion, 1);
    assert.equal(pack.schemaVersion, 1);
    assert.equal(manifest.schemaVersion, 1);
    assert.equal(book.id, id);
    assert.equal(manifest.bookId, id);
    assert.equal(manifest.title, id === 'blue' ? 'WSP Blue Book' : 'WSP Red Book');
    assert.equal(book.name, `${manifest.title}.pdf`);
    assert.match(manifest.revision, revision);
    assert.match(manifest.corpusRevision, revision);
    assert(Number.isFinite(Date.parse(manifest.preparedAt)));
    assert.equal(book.revision, manifest.revision);
    assert.equal(book.size, manifest.byteLength);
    assert(Number.isSafeInteger(book.size) && book.size > 0 && book.size <= 128 * 1024 * 1024);
    assert(typeof book.base64 === 'string' && /^[A-Za-z0-9+/]*={0,2}$/.test(book.base64));
    const pdf = Buffer.from(book.base64, 'base64');
    assert.equal(pdf.toString('base64'), book.base64, 'Noncanonical PDF encoding');
    assert.equal(pdf.length, book.size);
    assert.equal(pdf.subarray(0, 5).toString(), '%PDF-');
    assert.equal(digest(pdf), manifest.revision, 'Published PDF digest mismatch');
    assert(Array.isArray(pages) && pages.length > 0 && pages.length === manifest.pageCount);
    pages.forEach((page, index) => {
      exact(page, ['page', 'startOffset', 'endOffset', 'text'], `${id} page`);
      assert.equal(page.page, index + 1);
      assert.equal(page.startOffset, 0);
      assert(typeof page.text === 'string' && page.text.normalize('NFC') === page.text && !page.text.includes('\r'));
      assert.equal(page.endOffset, page.text.length);
    });
    assert(Array.isArray(citations));
    const ids = new Set(), cursors = pages.map(() => 0), sections = new Map();
    let previousPage = 0;
    for (const citation of citations) {
      exact(citation, ['id', 'location'], `${id} citation`);
      const location = citation.location;
      exact(location, ['bookId', 'revision', 'page', 'startOffset', 'endOffset', 'section', 'excerpt', 'digest'], `${id} location`);
      assert(typeof citation.id === 'string' && !ids.has(citation.id));
      ids.add(citation.id);
      assert.equal(location.bookId, id);
      assert.equal(location.revision, manifest.revision);
      assert(Number.isSafeInteger(location.page) && location.page >= 1 && location.page <= pages.length && location.page >= previousPage);
      const page = pages[location.page - 1], cursor = cursors[location.page - 1];
      assert(Number.isSafeInteger(location.startOffset) && Number.isSafeInteger(location.endOffset));
      assert(location.startOffset >= cursor && location.endOffset > location.startOffset && location.endOffset <= page.text.length);
      assert(location.endOffset - location.startOffset <= 2000);
      assert.equal(page.text.slice(cursor, location.startOffset).trim(), '', 'Gap in citation coverage');
      assert.equal(page.text.slice(location.startOffset, location.endOffset), location.excerpt);
      assert.equal(digest(location.excerpt), location.digest, 'Published citation digest mismatch');
      assert.match(citation.id, new RegExp(`^book:${id}:${location.page}:${location.startOffset}-${location.endOffset}:[a-f0-9]{16}$`));
      assert(location.section === null || (typeof location.section === 'string' && location.section.trim()));
      if (sections.has(location.page)) assert.equal(location.section, sections.get(location.page), 'Conflicting page section');
      sections.set(location.page, location.section);
      cursors[location.page - 1] = location.endOffset;
      previousPage = location.page;
    }
    pages.forEach((page, index) => assert.equal(page.text.slice(cursors[index]).trim(), '', 'Uncovered page text'));
    const outline = [];
    let currentSection = null;
    for (const [page, title] of sections) {
      if (title !== currentSection) {
        assert(title !== null, 'Published section unexpectedly reset');
        outline.push({ page, title, level: 0 });
        currentSection = title;
      }
    }
    assert.equal(knowledge.books[id].pdfRevision, manifest.revision);
    assert.equal(knowledge.books[id].corpusRevision, manifest.corpusRevision);
    assert.equal(knowledge.books[id].citationCount, knowledge.citationOrder[id].length);
    assert(knowledge.citationOrder[id].every(citationId => ids.has(citationId)), 'Knowledge references an absent citation');
    // Publication preserves source citation IDs/corpus authority while re-digesting
    // sanitized excerpts. The pinned HTML authenticates that established contract.
    return { manifest, pages, citations, outline, fileBytes: new Map([['book.pdf', pdf]]) };
  });
  return { catalog, knowledge: deepFreezeBookKnowledge(knowledge) };
}

export async function loadPublicationCatalog() {
  const [html, provenance, knowledge] = await Promise.all([
    readFile(new URL('../../../coach/index.html', import.meta.url), 'utf8'),
    readFile(new URL('../../../coach/provenance.json', import.meta.url), 'utf8'),
    readFile(new URL('../src/data/bookKnowledge.generated.json', import.meta.url)),
  ]);
  return parsePublication(html, JSON.parse(provenance).packagedSha256, knowledge);
}
