// The shared DeepSeek call: strict JSON, schema-checked, retried once; no key means 503 and the
// browser falls back to its scripted / rule-based turn. No provider requests are made.
import { afterEach, expect, test, vi } from 'vitest'
import { POST as interview } from '../api/interview.ts'
import { POST as session } from '../api/session.ts'
import { askDeepSeekJson, matches } from './deepseek.ts'
import { interviewTurn } from './interview.ts'

afterEach(() => {
  vi.unstubAllGlobals()
  vi.unstubAllEnvs()
})

const SCHEMA = {
  type: 'object',
  properties: {
    reply: { type: 'string' },
    current: { type: 'string', enum: ['a', 'done'] },
    updates: {
      type: 'array',
      items: {
        type: 'object',
        properties: { concept: { type: 'string', enum: ['a'] }, ok: { type: 'boolean' } },
        required: ['concept'],
        additionalProperties: false,
      },
    },
  },
  required: ['reply', 'current', 'updates'],
  additionalProperties: false,
}

test('replies are checked against the schema', () => {
  const good = { reply: 'Hi', current: 'a', updates: [{ concept: 'a', ok: true }] }
  expect(matches(SCHEMA, good)).toBe(true)
  expect(matches(SCHEMA, { ...good, extra: 1 })).toBe(false)
  expect(matches(SCHEMA, { ...good, current: 'b' })).toBe(false)
  expect(matches(SCHEMA, { reply: 'Hi', current: 'a' })).toBe(false)
  expect(matches(SCHEMA, { ...good, updates: [{ concept: 'a', ok: 'yes' }] })).toBe(false)
  expect(matches(SCHEMA, [good])).toBe(false)
  expect(matches({ type: 'number' }, 1)).toBe(false)
})

const reply = (content: unknown) => ({
  ok: true,
  status: 200,
  headers: new Headers(),
  text: async () =>
    JSON.stringify({ choices: [{ message: { content: JSON.stringify(content) } }] }),
})

test('a reply that breaks the schema is retried once, with the schema in the instructions', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', 'test-key')
  const fetch = vi
    .fn()
    .mockResolvedValueOnce(reply({ reply: 'Hi' }))
    .mockResolvedValueOnce(reply({ reply: 'Hi', current: 'done', updates: [] }))
  vi.stubGlobal('fetch', fetch)
  await expect(askDeepSeekJson('Tutor.', 'Student: hi', SCHEMA)).resolves.toEqual({
    reply: 'Hi',
    current: 'done',
    updates: [],
  })
  expect(fetch).toHaveBeenCalledTimes(2)
  const [url, init] = fetch.mock.calls[0]
  expect(url).toBe('https://api.deepseek.com/chat/completions')
  const body = JSON.parse(init.body)
  expect(body).toMatchObject({ model: 'deepseek-v4-pro', response_format: { type: 'json_object' } })
  expect(body.messages[0].content).toContain(JSON.stringify(SCHEMA))
  expect(JSON.parse(fetch.mock.calls[1][1].body).messages).toHaveLength(3)
})

test('two bad replies throw, so the app falls back', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', 'test-key')
  vi.stubGlobal('fetch', vi.fn().mockResolvedValue(reply({ nope: true })))
  await expect(askDeepSeekJson('Tutor.', 'x', SCHEMA)).rejects.toThrow('valid reply')
})

test('mock scoring keeps its prompt rules; only the model call changed', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', 'test-key')
  const fetch = vi
    .fn()
    .mockResolvedValue(
      reply({
        results: ['hit', 'missed'],
        takeaway: 'Skipped cash.',
        follow_up: '',
        reply: 'Okay.',
      }),
    )
  vi.stubGlobal('fetch', fetch)
  const result = await interviewTurn({
    kind: 'answer',
    role: 'Investment Banking',
    question: { q: 'Walk me through a DCF.', a: 'Project FCF...', keyPoints: ['FCF', 'WACC'] },
    followUps: false,
    last: false,
    history: [],
    answer: 'You project free cash flow.',
  })
  expect(result).toMatchObject({ results: ['hit', 'missed'], reply: 'Okay.' })
  const [system, input] = JSON.parse(fetch.mock.calls[0][1].body).messages.map(
    (m: { content: string }) => m.content,
  )
  expect(system).toContain('Write finance acronyms in capitals (DCF, EV, EBITDA, LBO, WACC, M&A).')
  expect(system).toContain('results: one per key point, in order (2)')
  expect(input).toContain('Key points to score, in order:\n0. FCF\n1. WACC')
})

test('without a DeepSeek key, study and mock turns answer 503 and make no request', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', '')
  const fetch = vi.fn()
  vi.stubGlobal('fetch', fetch)
  const request = () =>
    new Request('http://local/api', {
      method: 'POST',
      body: '{}',
      headers: { 'Content-Type': 'application/json' },
    })
  expect((await session(request())).status).toBe(503)
  expect((await interview(request())).status).toBe(503)
  expect(fetch).not.toHaveBeenCalled()
})
