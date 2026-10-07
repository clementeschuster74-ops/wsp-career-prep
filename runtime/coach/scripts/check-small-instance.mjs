import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { bookKnowledgeAuthority } from '../src/features/books/bookKnowledgeRuntime.js';
import { createDeepSeekCoachHandler, resolveAutomaticBookGrounding } from './deepseek-coach.mjs';

const authority = bookKnowledgeAuthority(JSON.parse(await readFile(new URL('../src/data/bookKnowledge.generated.json', import.meta.url))));
const noBooks = { schemaVersion: 1, status: 'no_match', authority, primaryNotes: [], passages: [] };
assert.deepEqual(resolveAutomaticBookGrounding({ bookGrounding: noBooks }, new Map(), null), noBooks,
  'Ordinary Coach requests must work without a loaded Books corpus');
assert.equal(resolveAutomaticBookGrounding({ bookGrounding: { ...noBooks, authority: { ...authority, indexRevision: 'sha256:' + '0'.repeat(64) } } }, new Map(), null), null,
  'An untrusted authority must still be rejected');

const handler = createDeepSeekCoachHandler({ apiKey: 'synthetic-only', catalog: [], bookKnowledge: null,
  logger: { info() {}, error() {} },
  fetch: async () => new Response('data: {"choices":[{"delta":{"content":"Synthetic Coach response."}}]}\n\ndata: [DONE]\n\n', { headers: { 'Content-Type': 'text/event-stream' } }),
});
const harness = createServer((request, response) => handler(request, response));
harness.listen(0, '127.0.0.1');
await once(harness, 'listening');
try {
  const origin = `http://127.0.0.1:${harness.address().port}`;
  const response = await fetch(origin + '/api/coach', { method: 'POST',
    headers: { Origin: origin, 'Content-Type': 'application/json', Accept: 'application/x-ndjson' },
    body: JSON.stringify({ protocolVersion: 2, requestId: 'memory-check-request', threadId: 'memory-check-thread',
      clientMessageId: 'memory-check-client', attemptId: 'memory-check-attempt', mode: 'general', modelTier: 'flash',
      thinkingEnabled: false, userMessage: 'Hello', bookGrounding: noBooks,
      catalogVersion: 'sha256:' + 'a'.repeat(64), flaggedQuestionIds: [], questionContexts: [], selectedMemoryContexts: [], history: [] }),
  });
  assert.equal(response.status, 200, 'The actual text-Coach handler must accept a corpus-free turn');
  assert.match(await response.text(), /Synthetic Coach response/);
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
