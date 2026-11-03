import { afterEach, expect, test, vi } from 'vitest'
import { POST as drill } from '../api/drill/index.ts'
import { POST as session } from '../api/session.ts'
import { POST as interview } from '../api/interview.ts'
import { POST as plan } from '../api/plan.ts'
import { POST as planNext } from '../api/plan/next.ts'
import { askDeepSeek, matches } from './deepseek.ts'

const request = (body: unknown, signal?: AbortSignal) =>
  new Request('http://local/api/drill', {
    method: 'POST',
    body: JSON.stringify(body),
    signal,
  })
const chat = {
  kind: 'chat',
  question: { q: 'Q', a: 'A', keyPoints: ['P'] },
  points: [],
  history: [],
  text: 'Private answer',
}
const providerReply = () =>
  Response.json({
    choices: [
      {
        message: {
          content: JSON.stringify({ reply: 'Good', off_topic: false, wants_retry: false }),
        },
      },
    ],
    usage: { prompt_tokens: 10, completion_tokens: 4 },
  })
afterEach(() => {
  vi.unstubAllGlobals()
  vi.unstubAllEnvs()
  vi.restoreAllMocks()
})

test('rejects malformed nested bodies without provider requests', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', 'synthetic')
  const fetch = vi.fn()
  vi.stubGlobal('fetch', fetch)
  for (const [post, body] of [
    [drill, { ...chat, history: [{ from: 'system', text: 'x' }] }],
    [session, { lesson: null }],
    [interview, { kind: 'summary', role: 'IB', answers: [{ q: 'x', score: 99, takeaway: '' }] }],
  ] as const) {
    const response = await post(request(body))
    expect(response.status).toBe(400)
    expect(await response.json()).toMatchObject({ error: 'bad_request' })
    expect(response.headers.get('x-request-id')).toBeTruthy()
  }
  expect(fetch).not.toHaveBeenCalled()
})

test('every endpoint answers malformed or incomplete bodies with 400, never the provider', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', 'synthetic')
  const fetch = vi.fn()
  vi.stubGlobal('fetch', fetch)
  for (const post of [drill, session, interview, plan, planNext]) {
    for (const body of [
      null,
      [],
      1,
      'x',
      {},
      { kind: '__proto__' },
      { kind: 'chat', question: 1 },
      { today: '2026-11-01', interviewDate: '2026-12-01' }, // dates only: the rest of a plan request is missing
      { candidates: [{ id: 'a', title: 'A', detail: '' }] }, // a next step with no learner
    ])
      expect((await post(request(body))).status).toBe(400)
  }
  expect(fetch).not.toHaveBeenCalled()
})

test('a drill question may carry its answer framework; other unknown or oversized fields still get 400', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', 'synthetic')
  const fetch = vi.fn().mockImplementation(() =>
    Response.json({
      choices: [{ message: { content: JSON.stringify({ explanation: 'Taught.' }) } }],
      usage: { prompt_tokens: 10, completion_tokens: 4 },
    }),
  )
  vi.stubGlobal('fetch', fetch)
  const explain = (question: object) => ({
    kind: 'explain',
    question: { ...chat.question, ...question },
    history: [],
  })
  expect((await drill(request(explain({ framework: ['Lead', 'Walk the cash'] })))).status).toBe(200)
  expect(fetch).toHaveBeenCalledTimes(1)
  for (const bad of [
    { extra: 1 },
    { framework: 'Lead' },
    { framework: [1] },
    { framework: Array(21).fill('step') },
  ])
    expect((await drill(request(explain(bad)))).status).toBe(400)
  expect(fetch).toHaveBeenCalledTimes(1)
})

test('an interview request may carry a format, long, a delivery and the setup’s format; other unknown fields still get 400', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', 'synthetic')
  const fetch = vi.fn().mockImplementation(() =>
    Response.json({
      choices: [
        { message: { content: JSON.stringify({ overall: 'Fine.', strengths: [], improve: [] }) } },
      ],
      usage: { prompt_tokens: 10, completion_tokens: 4 },
    }),
  )
  vi.stubGlobal('fetch', fetch)
  const answer = {
    kind: 'answer',
    role: 'IB',
    question: { q: 'Q', a: 'A', keyPoints: ['P'], framework: ['Lead'] },
    followUps: false,
    last: false,
    history: [],
    answer: 'x',
  }
  const summary = {
    kind: 'summary',
    role: 'IB',
    answers: [{ q: 'x', score: 9, takeaway: '', delivery: 'fail' }],
  }
  const coordinator = (setup: object) => ({
    kind: 'coordinator',
    message: 'm',
    answering: null,
    role: 'IB',
    setup,
    roles: ['IB'],
    topics: [],
    lists: { 'needs-work': 0, starred: 0, 'not-tried': 0 },
    history: [],
  })
  const ok = [
    { ...answer, format: 'coffee-chat', long: true },
    { ...answer, format: 'resume-story' },
    { ...summary, format: 'coffee-chat' },
    coordinator({ mix: 'behavioral', format: 'resume-story', from: 'resume-story', count: 1 }),
  ]
  for (const body of ok) expect((await interview(request(body))).status).not.toBe(400)
  for (const bad of [
    { ...answer, format: 'speed-dating' },
    { ...answer, long: 'yes' },
    { ...answer, extra: 1 },
    { ...summary, answers: [{ q: 'x', score: 9, takeaway: '', delivery: 'meh' }] },
    coordinator({ format: 'speed-dating' }),
  ])
    expect((await interview(request(bad))).status).toBe(400)
})

test('kill switch and concurrency stop calls, release after completion, and redact logs', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', 'synthetic-secret')
  vi.stubEnv('AI_DISABLED', '1')
  const fetch = vi.fn()
  vi.stubGlobal('fetch', fetch)
  expect((await drill(request(chat))).status).toBe(503)
  expect(fetch).not.toHaveBeenCalled()
  vi.stubEnv('AI_DISABLED', '')
  vi.stubEnv('AI_MAX_INFLIGHT', '1')
  let release!: (value: Response) => void
  fetch.mockImplementationOnce(
    () =>
      new Promise<Response>((resolve) => {
        release = resolve
      }),
  )
  const log = vi.spyOn(console, 'info').mockImplementation(() => {})
  const first = drill(request(chat))
  await vi.waitFor(() => expect(fetch).toHaveBeenCalledTimes(1))
  const overloaded = await drill(request(chat))
  expect(overloaded.status).toBe(503)
  expect(overloaded.headers.get('retry-after')).toBe('1')
  release(providerReply())
  expect((await first).status).toBe(200)
  fetch.mockResolvedValueOnce(providerReply())
  expect((await drill(request(chat))).status).toBe(200)
  const logs = JSON.stringify(log.mock.calls)
  expect(logs).not.toContain('Private answer')
  expect(logs).not.toContain('synthetic-secret')
  expect(logs).toContain('inputTokens')
})

test('cancels actual provider fetch when the caller disconnects', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', 'synthetic')
  let upstream!: AbortSignal
  const fetch = vi.fn(
    (_url, init) =>
      new Promise((_resolve, reject) => {
        upstream = init.signal
        upstream.addEventListener('abort', () => reject(upstream.reason), { once: true })
      }),
  )
  vi.stubGlobal('fetch', fetch)
  const abort = new AbortController()
  const pending = drill(request(chat, abort.signal))
  await vi.waitFor(() => expect(fetch).toHaveBeenCalledTimes(1))
  abort.abort()
  expect((await pending).status).toBe(502)
  expect(upstream.aborted).toBe(true)
  expect(fetch).toHaveBeenCalledTimes(1)
})

test('cardinality is enforced by the existing schema checker', () => {
  const schema = { type: 'array', items: { type: 'string' }, minItems: 2, maxItems: 2 }
  expect(matches(schema, ['one'])).toBe(false)
  expect(matches(schema, ['one', 'two', 'three'])).toBe(false)
  expect(matches(schema, ['one', 'two'])).toBe(true)
})

test('authorization failures are not retried and oversized streaming responses are cancelled', async () => {
  const fetch = vi
    .fn()
    .mockResolvedValueOnce(new Response('private provider error', { status: 401 }))
  vi.stubGlobal('fetch', fetch)
  await expect(askDeepSeek('system', 'input', (value) => value)).rejects.toThrow()
  expect(fetch).toHaveBeenCalledTimes(1)
  const cancel = vi.fn()
  fetch.mockResolvedValueOnce(
    new Response(
      new ReadableStream({
        pull(controller) {
          controller.enqueue(new Uint8Array(262145))
        },
        cancel,
      }),
    ),
  )
  await expect(askDeepSeek('system', 'input', (value) => value)).rejects.toThrow()
  expect(cancel).toHaveBeenCalledTimes(1)
  expect(fetch).toHaveBeenCalledTimes(2)
})

test('selected overload retry respects Retry-After and the shared deadline', async () => {
  const fetch = vi
    .fn()
    .mockResolvedValueOnce(new Response('', { status: 503, headers: { 'Retry-After': '0' } }))
    .mockResolvedValueOnce(Response.json({ choices: [{ message: { content: '{"ok":true}' } }] }))
  vi.stubGlobal('fetch', fetch)
  const started = performance.now()
  await expect(
    askDeepSeek('system', 'input', (value) => value, { timeoutMs: 1000 }),
  ).resolves.toEqual({ ok: true })
  expect(performance.now() - started).toBeGreaterThanOrEqual(190)
  expect(fetch).toHaveBeenCalledTimes(2)
  fetch.mockResolvedValueOnce(new Response('', { status: 429, headers: { 'Retry-After': '60' } }))
  await expect(
    askDeepSeek('system', 'input', (value) => value, { timeoutMs: 1000 }),
  ).rejects.toThrow()
  expect(fetch).toHaveBeenCalledTimes(3)
})

test('deadline aborts the underlying transport without retrying', async () => {
  let stopped = false
  const fetch = vi.fn(
    (_url, init) =>
      new Promise((_resolve, reject) => {
        init.signal.addEventListener(
          'abort',
          () => {
            stopped = true
            reject(init.signal.reason)
          },
          { once: true },
        )
      }),
  )
  vi.stubGlobal('fetch', fetch)
  await expect(
    askDeepSeek('system', 'input', (value) => value, { timeoutMs: 20 }),
  ).rejects.toThrow()
  expect(stopped).toBe(true)
  expect(fetch).toHaveBeenCalledTimes(1)
})

test('canonical request variants retain their accepted shapes, including optional mock counts', async () => {
  const { checkDrill, checkInterview, checkSession } = await import('./validation.ts')
  const question = { q: 'Q', a: 'A', keyPoints: ['Point'], note: 'Own note' }
  expect(
    checkDrill({
      kind: 'attempt',
      question,
      attempt: 2,
      final: true,
      helped: false,
      nudged: true,
      history: [],
      answer: '',
    }),
  ).not.toBeNull()
  expect(checkDrill({ kind: 'explain', question, history: [] })).not.toBeNull()
  expect(checkDrill(chat)).not.toBeNull()
  expect(
    checkInterview({
      kind: 'answer',
      question,
      role: 'IB',
      last: false,
      followUps: true,
      history: [],
      answer: '',
    }),
  ).not.toBeNull()
  expect(
    checkInterview({ kind: 'followup', question, role: 'IB', last: true, history: [], answer: '' }),
  ).not.toBeNull()
  expect(checkInterview({ kind: 'summary', role: 'IB', answers: [] })).not.toBeNull()
  expect(
    checkInterview({
      kind: 'coordinator',
      role: 'IB',
      answering: null,
      message: 'Start',
      history: [],
      setup: {
        mix: 'full',
        topics: [],
        difficulty: 'adaptive',
        length: 'quick',
        source: 'all',
        count: 10,
        whole: true,
      },
      roles: ['IB'],
      topics: ['Accounting'],
      lists: { 'needs-work': 0, starred: 0, 'not-tried': 1 },
    }),
  ).not.toBeNull()
  expect(
    checkSession({
      lesson: { title: 'L', intro: '' },
      syllabus: [],
      current: null,
      focus: null,
      history: [],
      status: {},
      text: '',
      fromDrill: null,
      record: [],
      inline: true,
      attached: null,
      files: [{ name: 'n', content: '' }],
    }),
  ).not.toBeNull()
  for (const check of [checkDrill, checkInterview, checkSession]) {
    for (const value of [null, [], 1, 'text', { kind: '__proto__' }])
      expect(check(value)).toBeNull()
  }
})

test('every AI request may carry the student model; a bad one gets 400 and no provider call', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', 'synthetic')
  const fetch = vi
    .fn()
    .mockImplementation(() => Response.json({ choices: [{ message: { content: '{}' } }] }))
  vi.stubGlobal('fetch', fetch)
  const learner = { role: 'Investment Banking', questions: { drilled: 2 }, recent: [] }
  const question = chat.question
  const sessionBody = {
    lesson: { title: 'T', intro: 'I' },
    syllabus: [],
    status: {},
    current: null,
    focus: null,
    history: [],
    text: '',
  }
  const answer = {
    kind: 'answer',
    role: 'IB',
    question,
    followUps: false,
    last: false,
    history: [],
    answer: 'x',
  }
  const cases = [
    [drill, { ...chat }],
    [drill, { kind: 'explain', question, history: [] }],
    [
      drill,
      {
        kind: 'attempt',
        question,
        attempt: 1,
        final: false,
        helped: false,
        history: [],
        answer: 'x',
      },
    ],
    [session, sessionBody],
    [interview, answer],
    [interview, { kind: 'summary', role: 'IB', answers: [] }],
  ] as const
  for (const [post, body] of cases) {
    const before = fetch.mock.calls.length
    expect((await post(request({ ...body, learner }))).status).not.toBe(400)
    expect(fetch.mock.calls.length).toBeGreaterThan(before)
    const calls = fetch.mock.calls.length
    for (const bad of [
      [],
      'x',
      { notes: 'x'.repeat(9000) },
      { a: { b: { c: { d: { e: { f: 1 } } } } } },
    ])
      expect((await post(request({ ...body, learner: bad }))).status).toBe(400)
    expect(fetch.mock.calls.length).toBe(calls)
  }
})

test('a client over its per-minute cap gets 429 with Retry-After while another client is served', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', 'synthetic')
  vi.stubEnv('AI_RATE_PER_MIN', '2')
  vi.stubEnv('AI_MAX_INFLIGHT', '8')
  const fetch = vi.fn().mockImplementation(() => providerReply())
  vi.stubGlobal('fetch', fetch)
  const from = (ip: string) =>
    new Request('http://local/api/drill', {
      method: 'POST',
      headers: { 'x-forwarded-for': `${ip}, 10.0.0.1` },
      body: JSON.stringify(chat),
    })
  expect((await drill(from('203.0.113.7'))).status).toBe(200)
  expect((await drill(from('203.0.113.7'))).status).toBe(200)
  const limited = await drill(from('203.0.113.7'))
  expect(limited.status).toBe(429)
  expect(Number(limited.headers.get('retry-after'))).toBeGreaterThan(0)
  expect(await limited.json()).toMatchObject({ error: 'rate_limited' })
  expect(fetch).toHaveBeenCalledTimes(2)
  expect((await drill(from('203.0.113.8'))).status).toBe(200)
  // Without the header (behind the gateway, which limits per IP itself) nobody is counted.
  for (let i = 0; i < 3; i++) expect((await drill(request(chat))).status).toBe(200)
})

test('a body over 1 MiB gets 413 without a provider call', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', 'synthetic')
  const fetch = vi.fn()
  vi.stubGlobal('fetch', fetch)
  const response = await drill(request({ ...chat, text: 'x'.repeat(1024 * 1024 + 1) }))
  expect(response.status).toBe(413)
  expect(fetch).not.toHaveBeenCalled()
})
