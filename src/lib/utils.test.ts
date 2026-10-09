import { expect, test } from 'vitest'
import { midSentence } from './utils'

test('mid-sentence titles keep acronyms in capitals', () => {
  expect(midSentence('DCF strengths and weaknesses')).toBe('DCF strengths and weaknesses')
  expect(midSentence('Free cash flow and EV/EBITDA')).toBe('free cash flow and EV/EBITDA')
  expect(midSentence('M&A accretion')).toBe('M&A accretion')
})
