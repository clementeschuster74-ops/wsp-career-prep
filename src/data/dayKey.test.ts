import { dayKey, isDay } from './dayKey'

test('a day is real only if the calendar has it', () => {
  expect(isDay('2026-02-28')).toBe(true)
  expect(isDay('2028-02-29')).toBe(true)
  expect(isDay('2026-02-29')).toBe(false)
  // Date would roll these into the next month
  expect(isDay('2026-02-30')).toBe(false)
  expect(isDay('2026-04-31')).toBe(false)
  expect(isDay('2026-13-45')).toBe(false)
  expect(isDay('9999-99-99')).toBe(false)
  expect(isDay('26-1-1')).toBe(false)
  expect(isDay('2026-10-09T00:00')).toBe(false)
})

test('a time falls on its local calendar day', () => {
  expect(dayKey(new Date(2026, 9, 9, 23, 59).getTime())).toBe('2026-10-09')
  expect(dayKey(new Date(2026, 0, 1, 0, 0).getTime())).toBe('2026-01-01')
  expect(isDay(dayKey(Date.now()))).toBe(true)
})
