import { expect, test } from 'vitest'
import { failureReason } from './request.ts'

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
