import { afterEach, expect, test, vi } from 'vitest'
import { failureReason } from './request.ts'

afterEach(() => {
  vi.unstubAllGlobals()
  vi.unstubAllEnvs()
  vi.restoreAllMocks()
})

test('the log names why an AI call failed without its content', () => {
  expect(failureReason(Object.assign(new Error('Provider unavailable.'), { status: 402 }))).toBe(
    'provider 402',
  )
  expect(failureReason(new DOMException('The operation timed out.', 'TimeoutError'))).toBe(
    'timeout',
  )
  expect(failureReason(new TypeError('fetch failed', { cause: { code: 'ECONNRESET' } }))).toBe(
    'network ECONNRESET',
  )
  expect(failureReason(new SyntaxError('Unexpected token'))).toBe('invalid reply')
  expect(failureReason('x')).toBe('unknown')
  // A header error quotes the key; only the error's kind is logged.
  const leaky = new TypeError('Invalid header value: "Bearer sk-secret\n"')
  expect(failureReason(leaky)).toBe('TypeError')
})

test('a failed reply whose body is not JSON still frees its in-flight slot', async () => {
  const { endpoint } = await import('./request.ts')
  process.env.AI_MAX_INFLIGHT = '1'
  const call = () =>
    endpoint(
      new Request('http://local/api/x', { method: 'POST', body: '{}' }),
      () => true,
      (v) => v,
      async () => new Response('not json', { status: 500 }),
    )
  try {
    expect((await call()).status).toBe(500)
    // With the slot leaked, this one would be refused as busy (503).
    expect((await call()).status).toBe(500)
  } finally {
    delete process.env.AI_MAX_INFLIGHT
  }
})

// A stand-in provider: the given pieces of the reply's JSON as server-sent events, then usage.
const usage = { prompt_tokens: 7, completion_tokens: 3 }
const provider = (...pieces: string[]) =>
  new Response(
    [
      ...pieces.map((content) => ({ choices: [{ delta: { content } }] })),
      // Some providers report the count on the last piece and again on its own.
      { choices: [{ delta: {}, finish_reason: 'stop' }], usage },
      { choices: [], usage },
    ]
      .map((chunk) => `data: ${JSON.stringify(chunk)}\n\n`)
      .join('') + 'data: [DONE]\n\n',
    { headers: { 'Content-Type': 'text/event-stream' } },
  )
const ask = async (accept?: string) => {
  const { endpoint } = await import('./request.ts')
  const { askDeepSeekJson } = await import('./deepseek.ts')
  const schema = {
    type: 'object',
    properties: { reply: { type: 'string' }, done: { type: 'boolean' } },
    required: ['reply', 'done'],
  }
  return endpoint(
    new Request('http://local/api/x', {
      method: 'POST',
      body: '{}',
      headers: accept ? { Accept: accept } : {},
    }),
    () => true,
    (v) => v,
    () => askDeepSeekJson('Tutor.', 'Student: hi', schema),
  )
}
const lines = async (response: Response) =>
  (await response.text())
    .trim()
    .split('\n')
    .map((line) => JSON.parse(line))

test('a browser that asks for it gets the reply as it is written, then the checked reply', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', 'test-key')
  const fetch = vi
    .fn()
    .mockResolvedValue(provider('{"reply":"Net inc', 'ome flows \\"down\\"', '.","done":true}'))
  vi.stubGlobal('fetch', fetch)
  const log = vi.spyOn(console, 'info').mockImplementation(() => {})
  const response = await ask('application/x-ndjson')
  expect(response.headers.get('content-type')).toBe('application/x-ndjson')
  expect(await lines(response)).toEqual([
    { text: 'Net inc' },
    { text: 'ome flows "down"' },
    { text: '.' },
    { done: { reply: 'Net income flows "down".', done: true } },
  ])
  // Logged once the last line is written: when the first words left, and the tokens counted once.
  expect(JSON.parse(log.mock.calls.at(-1)![0])).toMatchObject({
    status: 200,
    firstWords: expect.any(Number),
    inputTokens: 7,
    outputTokens: 3,
  })
  expect(JSON.parse(fetch.mock.calls[0][1].body)).toMatchObject({
    stream: true,
    stream_options: { include_usage: true },
  })
  // Without the header the provider is asked for one whole reply, as before.
  fetch.mockResolvedValue(
    Response.json({ choices: [{ message: { content: '{"reply":"Hi","done":true}' } }] }),
  )
  const plain = await ask()
  expect(plain.headers.get('content-type')).toBe('application/json')
  expect(await plain.json()).toEqual({ reply: 'Hi', done: true })
  expect(JSON.parse(fetch.mock.calls[1][1].body).stream).toBe(false)
})

test('a streamed reply that is rejected starts over, and one that fails says so', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', 'test-key')
  const fetch = vi
    .fn()
    .mockResolvedValueOnce(provider('{"reply":"First"}'))
    .mockResolvedValueOnce(provider('{"reply":"Second","done":false}'))
  vi.stubGlobal('fetch', fetch)
  expect(await lines(await ask('application/x-ndjson'))).toEqual([
    { text: 'First' },
    { restart: true },
    { text: 'Second' },
    { done: { reply: 'Second', done: false } },
  ])
  // Cut off after its first words, twice: the browser is told, and falls back as for any failure.
  const cut = () =>
    new Response('data: {"choices":[{"delta":{"content":"{\\"reply\\":\\"Half"}}]}\n\n', {
      headers: { 'Content-Type': 'text/event-stream' },
    })
  fetch.mockImplementation(async () => cut())
  const failed = await lines(await ask('application/x-ndjson'))
  expect(failed.at(-1)).toMatchObject({ error: 'ai_unavailable' })
  // The slot is free again: the next turn is admitted.
  fetch.mockImplementation(async () => provider('{"reply":"Hi","done":true}'))
  expect((await lines(await ask('application/x-ndjson'))).at(-1)).toEqual({
    done: { reply: 'Hi', done: true },
  })
})

test('a turn that fails before its first words is the same plain error as an unstreamed one', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', 'test-key')
  vi.stubGlobal('fetch', vi.fn().mockResolvedValue(new Response('', { status: 500 })))
  const response = await ask('application/x-ndjson')
  expect(response.status).toBe(502)
  expect(await response.json()).toMatchObject({ error: 'ai_unavailable' })
  // A provider that answers the stream request with one JSON body is read as one.
  vi.stubGlobal(
    'fetch',
    vi
      .fn()
      .mockResolvedValue(
        Response.json({ choices: [{ message: { content: '{"reply":"Hi","done":true}' } }] }),
      ),
  )
  expect(await (await ask('application/x-ndjson')).json()).toEqual({ reply: 'Hi', done: true })
})

test('a long streamed reply fits, and an endless one is cut off', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', 'test-key')
  // 2,000 tokens, each in an event padded as a real provider pads them (about 300 bytes).
  const event = (content: string) =>
    `data: ${JSON.stringify({ id: 'x'.repeat(200), choices: [{ delta: { content } }] })}\n\n`
  const long = (words: number) =>
    new Response(
      event('{"reply":"') +
        event('word ').repeat(words) +
        event('","done":true}') +
        'data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\n\ndata: [DONE]\n\n',
      { headers: { 'Content-Type': 'text/event-stream' } },
    )
  vi.stubGlobal(
    'fetch',
    vi.fn().mockImplementation(async () => long(2000)),
  )
  const reply = (await lines(await ask('application/x-ndjson'))).at(-1)
  expect(reply.done.reply).toHaveLength(2000 * 5)
  vi.stubGlobal(
    'fetch',
    vi.fn().mockImplementation(async () => long(60_000)),
  )
  expect((await lines(await ask('application/x-ndjson'))).at(-1)).toMatchObject({
    error: 'ai_unavailable',
  })
})

test('only the words of the reply are read from JSON still arriving', async () => {
  const { spokenSoFar } = await import('./deepseek.ts')
  const whole = JSON.stringify({
    quality: 'partial',
    results: ['hit', 'missed'],
    notes: ['You said "reply": well, {almost}.', 'x'],
    nested: { reply: 'not this one' },
    reply: 'Good start.\nLead with EBITDA — "then" tax 📈.',
    after: true,
  })
  const text = 'Good start.\nLead with EBITDA — "then" tax 📈.'
  // Every prefix gives a prefix of the reply: never another field, half an escape or half a character.
  for (let end = 0; end <= whole.length; end++) {
    const said = spokenSoFar(whole.slice(0, end), ['reply'])
    expect(text.startsWith(said)).toBe(true)
    expect(said).not.toMatch(/[\ud800-\udbff]$/)
  }
  expect(spokenSoFar(whole, ['reply'])).toBe(text)
  expect(spokenSoFar('{"explanation":"It links the three stat', ['explanation'])).toBe(
    'It links the three stat',
  )
  expect(spokenSoFar('{"reply":"caf\\u00e9 \\ud83d\\udcc8 ok', ['reply'])).toBe('café 📈 ok')
  for (const other of ['', '[{"reply":"x"}]', '"reply"', '{"reply":7}', '{"a":{"reply":"x"}}'])
    expect(spokenSoFar(other, ['reply'])).toBe('')
})

test('a mock answer shows the text that will be kept, in whatever order its keys arrive', async () => {
  const { spokenSoFar } = await import('./deepseek.ts')
  const keys = ['follow_up', 'reply']
  // The follow-up is said in place of the reply: the reply is never shown ahead of it.
  const cases: [Record<string, unknown>, string][] = [
    [{ results: ['hit'], follow_up: 'Why that multiple?', reply: 'Okay.' }, 'Why that multiple?'],
    [{ results: ['hit'], follow_up: '', reply: 'Got it.' }, 'Got it.'],
    [{ reply: 'Okay.', results: ['hit'], follow_up: 'Why that multiple?' }, 'Why that multiple?'],
    [{ reply: 'Got it.', follow_up: '', results: ['hit'] }, 'Got it.'],
  ]
  for (const [reply, kept] of cases) {
    const whole = JSON.stringify(reply)
    for (let end = 0; end <= whole.length; end++)
      expect(kept.startsWith(spokenSoFar(whole.slice(0, end), keys))).toBe(true)
    expect(spokenSoFar(whole, keys)).toBe(kept)
  }
  // A reply with no follow_up key in its schema is not held back for one.
  expect(spokenSoFar('{"reply":"Good st', ['reply'])).toBe('Good st')
  expect(spokenSoFar('{"reply":"Good st', keys)).toBe('')
})
