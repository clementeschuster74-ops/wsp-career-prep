import { expect, test } from 'vitest'
import { csvCell } from './insights'

test('a CSV text cell that a spreadsheet would run as a formula opens as text', () => {
  expect(csvCell('=HYPERLINK("http://x")')).toBe(`"'=HYPERLINK(""http://x"")"`)
  expect(csvCell('+1 555')).toBe("'+1 555")
  expect(csvCell('@SUM(A1)')).toBe("'@SUM(A1)")
  expect(csvCell('Ada, Lovelace')).toBe('"Ada, Lovelace"')
  expect(csvCell(-3)).toBe('-3')
  expect(csvCell(null)).toBe('')
})
