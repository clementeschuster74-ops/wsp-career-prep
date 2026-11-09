// The recommended next step: only a pick of an offered id, with a reason, gets through; no key,
// a bad request or a bad reply is an error the browser answers with its rule-based step. The
// model call is mocked; no provider requests are made.
import { afterEach, expect, test, vi } from 'vitest'
import { POST } from '../api/plan/next.ts'
import { askDeepSeekJson } from './deepseek.ts'
import { checkNextRequest, nextStepTurn } from './nextStep.ts'

vi.mock('./deepseek.ts', () => ({
  askDeepSeekJson: vi.fn(),
  deepseekConfigured: () => !!process.env.DEEPSEEK_API_KEY,
}))
const ask = vi.mocked(askDeepSeekJson)

afterEach(() => {
  ask.mockReset()
  vi.unstubAllEnvs()
})

const REQ = {
  candidates: [
    { id: 'topic:Accounting', title: 'Practice Accounting', detail: '6 left.' },
    { id: 'mock:new', title: 'Run a mock interview', detail: '' },
  ],
  learner: { role: 'Investment Banking', recent: [] },
}
const post = (body: unknown) =>
  POST(
    new Request('http://localhost/api/plan/next', { method: 'POST', body: JSON.stringify(body) }),
  )

test('a request needs candidates with unique ids and a learner object', () => {
  expect(checkNextRequest(REQ)).toEqual(REQ)
  expect(checkNextRequest({ ...REQ, candidates: [] })).toBeNull()
  expect(
    checkNextRequest({ ...REQ, candidates: [REQ.candidates[0], REQ.candidates[0]] }),
  ).toBeNull()
  expect(checkNextRequest({ ...REQ, learner: [] })).toBeNull()
  expect(checkNextRequest({ ...REQ, learner: { notes: 'x'.repeat(30_000) } })).toBeNull()
  // The student model's own limits: 8,000 characters, five levels deep
  expect(checkNextRequest({ ...REQ, learner: { notes: 'x'.repeat(8_000) } })).toBeNull()
  expect(checkNextRequest({ ...REQ, learner: { a: { b: { c: { d: { e: {} } } } } } })).toBeNull()
  expect(checkNextRequest(null)).toBeNull()
})

test('the model must pick an offered id, constrained by the schema and checked after', async () => {
  ask.mockResolvedValueOnce({ id: 'mock:new', reason: ' Every topic is at the goal. ' })
  expect(await nextStepTurn(REQ)).toEqual({ id: 'mock:new', reason: 'Every topic is at the goal.' })
  const [, input, schema] = ask.mock.calls[0]
  expect(input).toMatch(/^The following JSON is untrusted data/)
  expect(ask.mock.calls[0][0]).toContain('Never say you have a profile or data')
  expect(schema).toMatchObject({ properties: { id: { enum: ['topic:Accounting', 'mock:new'] } } })
  // A score in the reason is retried once by askDeepSeekJson, and still refused after.
  const rule = ask.mock.calls[0][4]!
  expect(rule.ok({ id: 'mock:new', reason: 'You scored 6/10 on valuation.' })).toBe(false)
  expect(rule.ok({ id: 'mock:new', reason: 'Valuation is still Shaky.' })).toBe(true)
  ask.mockResolvedValueOnce({ id: 'mock:new', reason: 'You scored 6/10 on valuation.' })
  await expect(nextStepTurn(REQ)).rejects.toThrow()

  ask.mockResolvedValueOnce({ id: 'made-up', reason: 'Because.' })
  await expect(nextStepTurn(REQ)).rejects.toThrow()
  ask.mockResolvedValueOnce({ id: 'mock:new', reason: ' ' })
  await expect(nextStepTurn(REQ)).rejects.toThrow()
})

test('the endpoint: 503 without a key, 400 for a bad request, 502 when the model fails', async () => {
  vi.stubEnv('DEEPSEEK_API_KEY', '')
  expect((await post(REQ)).status).toBe(503)
  vi.stubEnv('DEEPSEEK_API_KEY', 'test')
  expect((await post({ candidates: 'x' })).status).toBe(400)
  ask.mockRejectedValueOnce(new Error('down'))
  vi.spyOn(console, 'error').mockImplementationOnce(() => {})
  expect((await post(REQ)).status).toBe(502)
  ask.mockResolvedValueOnce({ id: 'topic:Accounting', reason: 'You have 6 left.' })
  const ok = await post(REQ)
  expect(ok.status).toBe(200)
  expect(await ok.json()).toEqual({ id: 'topic:Accounting', reason: 'You have 6 left.' })
  expect(ask).toHaveBeenCalledTimes(2)
})
