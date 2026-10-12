import assert from 'node:assert/strict'
import { once } from 'node:events'
import { createServer } from 'node:http'
import { createDeepSeekCoachHandler } from './deepseek-coach.mjs'
import { createStudyPlaylistHandlers } from './study-playlist-generation.mjs'
import { loadQuestionBankRetrieval } from './question-bank-retrieval.mjs'
const questionBankRetrieval = await loadQuestionBankRetrieval()

async function send({
  disabled = false,
  timeout = false,
  path = '/api/coach/title',
  body = { firstLearnerMessage: 'Synthetic prompt' },
  stream = false,
  playlist = false,
}) {
  const logs = []
  let calls = 0,
    cancelled = false
  const options = {
    apiKey: 'synthetic',
    providerTimeoutMs: timeout ? 30 : 1000,
    questionBankRetrieval,
    logger: {
      info(message) {
        logs.push(message)
      },
    },
    fetch: async () => {
      calls += 1
      if (timeout)
        return new Response(
          new ReadableStream({
            cancel() {
              cancelled = true
            },
          }),
          { headers: { 'Content-Type': stream ? 'text/event-stream' : 'application/json' } },
        )
      return Response.json({ choices: [{ message: { content: 'Synthetic title' } }] })
    },
  }
  const handler = playlist
    ? createStudyPlaylistHandlers(options).handleGenerate
    : createDeepSeekCoachHandler(options)
  const server = createServer(handler).listen(0, '127.0.0.1')
  await once(server, 'listening')
  try {
    if (disabled) process.env.AI_DISABLED = '1'
    const origin = `http://127.0.0.1:${server.address().port}`
    const response = await fetch(origin + path, {
      method: 'POST',
      signal: AbortSignal.timeout(1000),
      headers: {
        'X-Request-Id': 'synthetic-request',
        Origin: origin,
        'Content-Type': 'application/json',
        Accept: stream ? 'application/x-ndjson' : 'application/json',
      },
      body: JSON.stringify(body),
    })
    const text = await response.text()
    assert.equal(response.headers.get('x-request-id'), 'synthetic-request')
    assert(logs.length > 0)
    assert(logs.some((message) => JSON.parse(message).requestId === 'synthetic-request'))
    assert(
      logs.every(
        (message) => !message.includes('Synthetic prompt') && !message.includes('Synthetic title'),
      ),
    )
    if (stream && timeout)
      assert.deepEqual(JSON.parse(text.trim().split('\n').at(-1)), {
        type: 'error',
        code: 'retryable_failure',
      })
    if (playlist)
      assert.deepEqual(JSON.parse(text), {
        schemaVersion: 1,
        status: 'failed',
        code: 'unavailable',
      })
    return { status: response.status, calls, cancelled }
  } finally {
    delete process.env.AI_DISABLED
    server.closeAllConnections()
    await new Promise((resolve) => server.close(resolve))
  }
}
assert.deepEqual(await send({ disabled: true }), { status: 503, calls: 0, cancelled: false })
assert.deepEqual(await send({ timeout: true }), { status: 503, calls: 1, cancelled: true })
assert.deepEqual(await send({}), { status: 200, calls: 1, cancelled: false })
console.log(
  'Coach provider guards: kill switch, blocked body deadline/cancellation, unchanged success.',
)

const { createCoachWebSearch } = await import('./coach-web-search.mjs')
let braveCalls = 0
const search = createCoachWebSearch('synthetic', async () => {
  braveCalls += 1
  return Response.json({ type: 'search' })
})
process.env.AI_DISABLED = 'true'
try {
  await assert.rejects(search('synthetic public topic', new AbortController().signal))
} finally {
  delete process.env.AI_DISABLED
}
assert.equal(braveCalls, 0)

for (const [path, body] of [
  ['/api/coach/note-cleanup', { note: 'Synthetic note' }],
  [
    '/api/coach/passage-summary',
    { passage: 'Synthetic passage', contextBefore: '', contextAfter: '' },
  ],
]) {
  assert.deepEqual(await send({ path, body, disabled: true }), {
    status: 503,
    calls: 0,
    cancelled: false,
  })
  assert.deepEqual(await send({ path, body, timeout: true }), {
    status: 503,
    calls: 1,
    cancelled: true,
  })
  assert.deepEqual(await send({ path, body }), { status: 200, calls: 1, cancelled: false })
}
const { readFile } = await import('node:fs/promises')
const authority = JSON.parse(
  await readFile(new URL('../../../coach/book-authority.json', import.meta.url)),
)
const { catalogVersion } = JSON.parse(
  await readFile(new URL('../src/data/questionBankManifest.generated.json', import.meta.url)),
)
const main = {
  protocolVersion: 2,
  requestId: 'guard-request',
  threadId: 'guard-thread',
  clientMessageId: 'guard-message',
  attemptId: 'guard-attempt',
  mode: 'general',
  modelTier: 'flash',
  thinkingEnabled: false,
  userMessage: 'Hello',
  bookGrounding: {
    schemaVersion: 1,
    status: 'no_match',
    authority,
    primaryNotes: [],
    passages: [],
  },
  catalogVersion,
  flaggedQuestionIds: [],
  questionContexts: [],
  selectedMemoryContexts: [],
  history: [],
}
assert.deepEqual(await send({ path: '/api/coach', body: main, stream: true, disabled: true }), {
  status: 503,
  calls: 0,
  cancelled: false,
})
assert.deepEqual(await send({ path: '/api/coach', body: main, stream: true, timeout: true }), {
  status: 200,
  calls: 1,
  cancelled: true,
})

const { withProviderAdmission } = await import('./deepseek-coach.mjs')
let entered = 0,
  release
const gate = new Promise((resolve) => {
  release = resolve
})
const admitted = withProviderAdmission(
  async () => {
    entered += 1
    await gate
  },
  { info() {} },
)
const request = () => ({ headers: {}, resume() {} })
const response = () => ({
  setHeader() {},
  writeHead(status) {
    this.status = status
  },
  end(body) {
    this.body = body
  },
})
const active = Array.from({ length: 8 }, () => admitted(request(), response()))
const rejected = response()
await admitted(request(), rejected)
assert.equal(entered, 8)
assert.equal(rejected.status, 503)
const playlistRejected = response()
await createStudyPlaylistHandlers({ logger: { info() {} } }).handleGenerate(
  request(),
  playlistRejected,
)
release()
await Promise.all(active)
assert.deepEqual(JSON.parse(playlistRejected.body), {
  schemaVersion: 1,
  status: 'failed',
  code: 'unavailable',
})
console.log(
  'All Coach auxiliary routes and main stream terminate blocked bodies; shared eight-operation cap and Brave kill switch pass.',
)

const playlistBody = {
  schemaVersion: 1,
  requestId: 'a95802b4-9f02-4a38-821b-800a9ec8b841',
  description: 'Accounting',
  count: 1,
  shape: { kind: 'technical' },
  catalogVersion,
}
assert.deepEqual(
  await send({
    playlist: true,
    path: '/api/study-playlists/generate',
    body: playlistBody,
    disabled: true,
  }),
  { status: 503, calls: 0, cancelled: false },
)
assert.deepEqual(
  await send({
    playlist: true,
    path: '/api/study-playlists/generate',
    body: playlistBody,
    timeout: true,
  }),
  { status: 503, calls: 1, cancelled: true },
)
console.log(
  'Playlist kill switch, bounded provider body and overload schema pass; production deadline remains 120 seconds.',
)
