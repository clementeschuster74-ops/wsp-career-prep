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
})
