import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { bookKnowledgeAuthority } from '../src/features/books/bookKnowledgeRuntime.js';
import { createDeepSeekCoachHandler, resolveAutomaticBookGrounding } from './deepseek-coach.mjs';
import { loadQuestionBankRetrieval } from './question-bank-retrieval.mjs';

const authority = bookKnowledgeAuthority(JSON.parse(await readFile(new URL('../src/data/bookKnowledge.generated.json', import.meta.url))));
const noBooks = { schemaVersion: 1, status: 'no_match', authority, primaryNotes: [], passages: [] };
assert.deepEqual(resolveAutomaticBookGrounding({ bookGrounding: noBooks }, new Map(), null), noBooks,
  'Ordinary Coach requests must work without a loaded Books corpus');
assert.equal(resolveAutomaticBookGrounding({ bookGrounding: { ...noBooks, authority: { ...authority, indexRevision: 'sha256:' + '0'.repeat(64) } } }, new Map(), null), null,
  'An untrusted authority must still be rejected');

const questionBankRetrieval = await loadQuestionBankRetrieval();
const [question] = questionBankRetrieval.createContexts([{ questionId: 'ACC-1' }], { answerAccess: 'hidden' });
assert(question, 'The attached question must come from the canonical release corpus');
const general = { protocolVersion: 2, requestId: 'memory-check-request', threadId: 'memory-check-thread',
  clientMessageId: 'memory-check-client', attemptId: 'memory-check-attempt', mode: 'general', modelTier: 'flash',
  thinkingEnabled: false, userMessage: 'Hello! Can you please explain how a DCF works?', bookGrounding: noBooks,
  catalogVersion: question.catalogVersion, flaggedQuestionIds: [], questionContexts: [], selectedMemoryContexts: [], history: [] };
function withGrounding(request) {
  const sources = request.questionContexts.map(context => ({ sourceType: 'bank_question', sourceId: context.questionId,
    revision: { catalogVersion: context.catalogVersion, promptRevision: context.promptRevision, answerRevision: context.answerRevision },
    score: 1, access: 'hidden', budgetBytes: Buffer.byteLength(JSON.stringify(context)) }));
  const sourceBytes = sources.reduce((sum, source) => sum + source.budgetBytes, 0);
  return { ...request, grounding: { protocolVersion: 1, intent: sources.length ? 'bank' : 'book', query: request.userMessage, sources,
    budget: { targetBytes: 96 * 1024, hardBytes: 128 * 1024, usedBytes: sourceBytes, sourceBytes, historyBytes: 0, memoryBytes: 0,
      selectedCounts: { book_passage: 0, bank_question: sources.length, history: 0, memory: 0 }, omissions: [] } } };
}
const attached = withGrounding({ ...general, mode: 'question', userMessage: 'Help me understand this question.', questionContexts: [question] });
let providerCalls = 0;
const handler = createDeepSeekCoachHandler({ apiKey: 'synthetic-only', catalog: [], bookKnowledge: null, questionBankRetrieval,
  logger: { info() {}, error() {} },
  fetch: async () => {
    providerCalls += 1;
    return new Response('data: {"choices":[{"delta":{"content":"Synthetic Coach response."},"finish_reason":"stop"}]}\n\ndata: [DONE]\n\n',
      { headers: { 'Content-Type': 'text/event-stream' } });
  },
});
const harness = createServer((request, response) => handler(request, response));
harness.listen(0, '127.0.0.1');
await once(harness, 'listening');
try {
  const origin = `http://127.0.0.1:${harness.address().port}`;
  const send = (payload, requestOrigin = origin) => fetch(origin + '/api/coach', { method: 'POST',
    headers: { Origin: requestOrigin, 'Content-Type': 'application/json', Accept: 'application/x-ndjson' }, body: JSON.stringify(payload),
  });
  for (const payload of [general, withGrounding(general), attached]) {
    const response = await send(payload);
    assert.equal(response.status, 200, 'Legacy, freeform DCF and attached-question turns must work without Books');
    const events = (await response.text()).trim().split('\n').map(line => JSON.parse(line));
    assert(events.some(event => event.type === 'delta' && event.text.includes('Synthetic Coach response.')));
    assert.deepEqual(events.at(-1), { type: 'done', finishReason: 'complete' });
    assert(!events.some(event => event.type === 'error'));
  }
  assert.equal(providerCalls, 3);
  const forgedAuthority = { ...noBooks, authority: { ...authority, indexRevision: 'sha256:' + '0'.repeat(64) } };
  const forgedQuestion = { ...question, promptRevision: 'sha256:' + '0'.repeat(64) };
  for (const [payload, requestOrigin, status] of [
    [withGrounding({ ...general, bookGrounding: forgedAuthority }), origin, 422],
    [withGrounding({ ...attached, questionContexts: [forgedQuestion] }), origin, 422],
    [withGrounding(general), 'https://untrusted.example', 403],
  ]) {
    const response = await send(payload, requestOrigin);
    assert.equal(response.status, status);
    await response.text();
    assert.equal(providerCalls, 3, 'Invalid context and foreign origins must be rejected before provider access');
  }
} finally { harness.closeAllConnections(); await new Promise(resolve => harness.close(resolve)); }

const child = spawn(process.execPath, ['--max-old-space-size=64', '--max-semi-space-size=4', 'scripts/serve-dist.mjs', '--port', '0'], {
  cwd: new URL('../', import.meta.url),
  // A synthetic key enables corpus validation, but no request calls a provider.
  env: { PATH: process.env.PATH, DEEPSEEK_API_KEY: 'synthetic-memory-check' },
  stdio: ['ignore', 'pipe', 'pipe'],
});
let output = '', errors = '';
child.stdout.on('data', bytes => { output += bytes; });
child.stderr.on('data', bytes => { errors += bytes; });
try {
  let origin;
  for (let attempt = 0; attempt < 100; attempt++) {
    assert.equal(child.exitCode, null, errors);
    origin = output.match(/http:\/\/127\.0\.0\.1:\d+/)?.[0];
    if (origin) break;
    await new Promise(resolve => setTimeout(resolve, 100));
  }
  assert(origin, 'Coach must start with its question corpus available');
  const listing = await fetch(`${origin}/api/books`);
  assert.equal(listing.status, 200);
  assert.deepEqual((await listing.json()).books, [], 'Books must not be loaded on the 512 MB release');
  const config = await fetch(`${origin}/coach-config.js`);
  assert.equal(config.status, 200);
  assert.match(await config.text(), /"endpoint":"\/api\/coach"/);
  console.log('Books absent; Coach and validated question retrieval remain available. No provider calls.');
} finally {
  if (child.exitCode === null) { child.kill('SIGTERM'); await once(child, 'exit'); }
}
