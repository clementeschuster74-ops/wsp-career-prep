// Native web search: the Coach decides per message, grounds on search excerpts with sources,
// and says plainly when it couldn't look something up. Synthetic provider and search only.
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { bookKnowledgeAuthority } from '../src/features/books/bookKnowledgeRuntime.js';
import { createDeepSeekCoachHandler } from './deepseek-coach.mjs';
import { loadQuestionBankRetrieval } from './question-bank-retrieval.mjs';

const authority = bookKnowledgeAuthority(JSON.parse(await readFile(new URL('../src/data/bookKnowledge.generated.json', import.meta.url))));
const questionBankRetrieval = await loadQuestionBankRetrieval();
const [question] = questionBankRetrieval.createContexts([{ questionId: 'ACC-1' }], { answerAccess: 'hidden' });
const request = userMessage => ({ protocolVersion: 2, requestId: 'search-check', threadId: 'search-thread',
  clientMessageId: 'search-client', attemptId: 'search-attempt', mode: 'general', modelTier: 'flash', thinkingEnabled: false,
  userMessage, bookGrounding: { schemaVersion: 1, status: 'no_match', authority, primaryNotes: [], passages: [] },
  catalogVersion: question.catalogVersion, flaggedQuestionIds: [], questionContexts: [], selectedMemoryContexts: [], history: [] });
const result = { title: 'Daily Treasury Par Yield Curve Rates', url: 'https://home.treasury.gov/rates', excerpt: '10 Yr 4.10' };

async function ask(userMessage, searchWeb) {
  const calls = { decisions: [], searches: [], answers: [] };
  const handler = createDeepSeekCoachHandler({ apiKey: 'synthetic-only', catalog: [], bookKnowledge: null, questionBankRetrieval,
    logger: { info() {}, error() {} },
    searchWeb: searchWeb && (async query => { calls.searches.push(query); return searchWeb(query); }),
    fetch: async (_url, { body }) => {
      const payload = JSON.parse(body);
      if (!payload.stream) {
        calls.decisions.push(payload.messages.at(-1).content);
        return Response.json({ choices: [{ message: { content: /WACC/.test(payload.messages.at(-1).content) ? 'ANSWER' : 'SEARCH' } }] });
      }
      calls.answers.push(JSON.stringify(payload.messages));
      return new Response('data: {"choices":[{"delta":{"content":"Synthetic answer [1]."},"finish_reason":"stop"}]}\n\ndata: [DONE]\n\n',
        { headers: { 'Content-Type': 'text/event-stream' } });
    },
  });
  const server = createServer(handler).listen(0, '127.0.0.1');
  await once(server, 'listening');
  try {
    const origin = `http://127.0.0.1:${server.address().port}`;
    const response = await fetch(origin + '/api/coach', { method: 'POST', body: JSON.stringify(request(userMessage)),
      headers: { Origin: origin, 'Content-Type': 'application/json', Accept: 'application/x-ndjson' } });
    assert.equal(response.status, 200);
    const events = (await response.text()).trim().split('\n').map(line => JSON.parse(line));
    assert.deepEqual(events.at(-1), { type: 'done', finishReason: 'complete' });
    return { ...calls, text: events.filter(event => event.type === 'delta').map(event => event.text).join('') };
  } finally { server.closeAllConnections(); server.close(); }
}

const unavailable = 'Live web search was not available';
const concept = await ask('What is WACC?', async () => [result]);
assert.equal(concept.searches.length, 0, 'Timeless concepts must not search');
assert(!concept.answers[0].includes('WEB SEARCH RESULTS') && !concept.answers[0].includes(unavailable));
assert(!concept.text.includes('Web sources'));

const current = await ask("What's the current 10-year Treasury yield?", async () => [result]);
assert.deepEqual(current.decisions, ["What's the current 10-year Treasury yield?"], 'The decision sees only the typed message');
assert.deepEqual(current.searches, ["What's the current 10-year Treasury yield?"]);
assert(current.answers[0].includes('WEB SEARCH RESULTS') && current.answers[0].includes(result.url));
assert(current.text.includes(`### Web sources\n1. [${result.title}](<${result.url}>)`), 'Answers cite the search sources');

for (const searchWeb of [null, async () => [], async () => { throw new Error('down'); }]) {
  const fallback = await ask("What's the current 10-year Treasury yield?", searchWeb);
  assert.equal(fallback.decisions.length, searchWeb ? 1 : 0, 'No search key means no decision call');
  assert(fallback.answers[0].includes(unavailable) && !fallback.answers[0].includes('WEB SEARCH RESULTS'),
    'Without results the Coach is told to say plainly it could not look this up');
  assert(!fallback.text.includes('Web sources'), 'Never fake sources');
}
console.log('Native web search: concepts answer directly, current facts search with sources, no key or no results falls back honestly.');
