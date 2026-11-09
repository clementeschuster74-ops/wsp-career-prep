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
  // A header error quotes the whole value, key included: only its type is logged.
  expect(
    failureReason(new TypeError('Headers.append: "Bearer sk-secret" is an invalid header value.')),
  ).toBe('TypeError')
  // The app's own failures are named, so they stay apart in the log.
  expect(
    failureReason(Object.assign(new Error('AI unavailable.'), { name: 'AIUnavailable' })),
  ).toBe('AIUnavailable')
})
