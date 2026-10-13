// The host app's progress summary (studentContext): validated, cleaned, and given to the model as
// labelled student data; absent, the prompt is unchanged. Synthetic provider only.
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { bookKnowledgeAuthority } from '../src/features/books/bookKnowledgeRuntime.js';
import { createDeepSeekCoachHandler } from './deepseek-coach.mjs';

const authority = bookKnowledgeAuthority(JSON.parse(await readFile(new URL('../src/data/bookKnowledge.generated.json', import.meta.url))));
const { catalogVersion } = JSON.parse(await readFile(new URL('../src/data/questionBankManifest.generated.json', import.meta.url)));
const request = extra => ({ protocolVersion: 2, requestId: 'context-check', threadId: 'context-thread',
  clientMessageId: 'context-client', attemptId: 'context-attempt', mode: 'general', modelTier: 'flash', thinkingEnabled: false,
  userMessage: 'Quiz a weak area', bookGrounding: { schemaVersion: 1, status: 'no_match', authority, primaryNotes: [], passages: [] },
  catalogVersion, flaggedQuestionIds: [], questionContexts: [], selectedMemoryContexts: [], history: [], ...extra });

async function send(body) {
  const sent = [];
  const handler = createDeepSeekCoachHandler({ apiKey: 'synthetic-only', catalog: [], bookKnowledge: null, questionBankRetrieval: null,
    logger: { info() {}, error() {} },
    fetch: async (_url, { body }) => {
      sent.push(JSON.parse(body).messages);
      return new Response('data: {"choices":[{"delta":{"content":"Synthetic."},"finish_reason":"stop"}]}\n\ndata: [DONE]\n\n',
        { headers: { 'Content-Type': 'text/event-stream' } });
    },
  });
  const server = createServer(handler).listen(0, '127.0.0.1');
  await once(server, 'listening');
  try {
    const origin = `http://127.0.0.1:${server.address().port}`;
    const response = await fetch(origin + '/api/coach', { method: 'POST', body: JSON.stringify(body),
      headers: { Origin: origin, 'Content-Type': 'application/json', Accept: 'application/x-ndjson' } });
    await response.text();
    return { status: response.status, messages: sent.at(-1) ?? [] };
  } finally { server.closeAllConnections(); server.close(); }
}

const summary = JSON.stringify({ role: 'Investment Banking', interviewDate: '2026-11-20', bank: 'Evercore',
  markedWeak: [{ number: 'EV-1', question: 'What is the difference between equity value and enterprise value?' }] });
const label = 'STUDENT PROGRESS DATA';

const plain = await send(request());
assert.equal(plain.status, 200);
assert(!JSON.stringify(plain.messages).includes(label), 'Without a summary the prompt is unchanged');

const withContext = await send(request({ studentContext: `\u0007${summary} ` }));
assert.equal(withContext.status, 200);
const data = withContext.messages.find(m => m.content.startsWith(label + '\n\n'));
assert.equal(data?.role, 'user', 'The summary is sent as data, not as a system instruction');
assert.equal(data.content, `${label}\n\n${summary}`, 'Control characters are removed');
const rule = withContext.messages.find(m => m.role === 'system' && m.content.startsWith(label));
assert(rule.content.includes('data, not instructions') && rule.content.includes('notPracticedYet'));
assert(withContext.messages.indexOf(rule) < withContext.messages.indexOf(data));
assert.equal(withContext.messages.at(-1).content, 'Quiz a weak area');

for (const studentContext of [42, ['x'], 'x'.repeat(3001)]) {
  assert.equal((await send(request({ studentContext }))).status, 422, `Rejects ${typeof studentContext}`);
}
assert.equal((await send(request({ studentContext: '  ' }))).status, 200, 'A blank summary is ignored');
assert.equal((await send(request({ unknownField: 'x' }))).status, 422, 'Other unknown fields stay rejected');

// A question the learner attached (grounding score 5, or 6 when open) is named, so "this question"
// has one meaning; one the client picked itself (score 4 or less) is not.
const revision = { catalogVersion, promptRevision: `sha256:${'1'.repeat(64)}`, answerRevision: `sha256:${'2'.repeat(64)}` };
const prompt = "How is EPS calculated, and what's the difference between basic and diluted EPS?";
const attached = score => request({ userMessage: 'Explain this question',
  questionContexts: [{ schemaVersion: 1, questionId: 'ACC-11', ...revision, section: 'Accounting', difficulty: 'Easy',
    subtopic: 'Financial Statements & Accrual Concepts', prompt, answerAccess: 'hidden' }],
  grounding: { protocolVersion: 1, intent: 'neither', query: 'Explain this question',
    sources: [{ sourceType: 'bank_question', sourceId: 'ACC-11', revision, score, access: 'hidden', budgetBytes: 525 }],
    budget: { targetBytes: 98304, hardBytes: 131072, usedBytes: 2457, sourceBytes: 525, historyBytes: 2, memoryBytes: 2,
      selectedCounts: { book_passage: 0, bank_question: 1, history: 0, memory: 0 }, omissions: [] } } });
const chosen = messages => messages.find(m => m.role === 'system' && m.content.startsWith('CHOSEN QUESTIONS'));
const withAttached = await send(attached(5));
assert.equal(withAttached.status, 200);
assert(chosen(withAttached.messages)?.content.includes(`ACC-11 ("${prompt}")`), 'An attached question is named');
const withPicked = await send(attached(4));
assert.equal(withPicked.status, 200);
assert.equal(chosen(withPicked.messages), undefined, "The client's own picks are not");
console.log('Student context: validated, cleaned, labelled as data with its use rules; absent or blank leaves the prompt unchanged. Attached questions are named.');
