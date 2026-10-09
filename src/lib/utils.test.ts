import { expect, test } from 'vitest'
import { midSentence } from './utils'

test('mid-sentence titles keep acronyms in capitals', () => {
  expect(midSentence('DCF strengths and weaknesses')).toBe('DCF strengths and weaknesses')
  expect(midSentence('Free cash flow and EV/EBITDA')).toBe('free cash flow and EV/EBITDA')
  expect(midSentence('M&A accretion')).toBe('M&A accretion')
})

test('days until an interview date', async () => {
  const { daysUntil } = await import('./goals')
  const now = new Date(2026, 9, 9, 15).getTime()
  expect(daysUntil('2026-10-09', now)).toBe(0)
  expect(daysUntil('2026-10-31', now)).toBe(22)
  expect(daysUntil('2026-10-01', now)).toBe(-8)
})
