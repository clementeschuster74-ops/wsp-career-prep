import { expect, test } from 'vitest'
import {
  dayNumber,
  groupItFor,
  isOpen,
  orderUpFor,
  pastWeeks,
  shuffle,
  weekDays,
  weekOf,
  withoutCue,
} from './games'
import groupItPuzzles from './games/group-it.json'
import { ROLES } from './curriculum'
import { askTierOf } from './relevance'
import { TOPIC_QUESTIONS } from './questions'

const all = Object.values(TOPIC_QUESTIONS).flat()

test('every Group It puzzle has four groups of four, sixteen different terms', () => {
  for (const puzzle of groupItPuzzles) {
    expect(puzzle.groups).toHaveLength(4)
    for (const g of puzzle.groups) expect(g.words).toHaveLength(4)
    const terms = puzzle.groups.flatMap((g) => g.words)
    expect(new Set(terms.map((t) => t.toLowerCase())).size).toBe(16)
    expect(JSON.stringify(puzzle)).not.toContain('—')
  }
})

test('the day number counts from the first Monday; each day has its own puzzle, looping', () => {
  expect([dayNumber('2026-09-07'), dayNumber('2026-09-08'), dayNumber('2026-10-07')]).toEqual([
    1, 2, 31,
  ])
  // Before the start there is still day 1
  expect(dayNumber('2026-08-01')).toBe(1)
  const n = groupItPuzzles.length
  expect(groupItFor(1).puzzle).toBe(groupItFor(1 + n).puzzle)
  expect(groupItFor(1).puzzle).not.toBe(groupItFor(2).puzzle)
  // The tiles are all sixteen terms, in the same order for everyone that day, not in group order
  const { puzzle, tiles } = groupItFor(3)
  expect([...tiles].sort()).toEqual(puzzle.groups.flatMap((g) => g.words).sort())
  expect(groupItFor(3).tiles).toEqual(tiles)
  expect(tiles).not.toEqual(puzzle.groups.flatMap((g) => g.words))
})

test('a week runs Monday to Sunday; the archive goes back to the first week, newest first', () => {
  // 2026-10-09 is a Friday
  const now = new Date(2026, 9, 9, 15).getTime()
  expect(weekDays(now)).toEqual([
    '2026-10-05',
    '2026-10-06',
    '2026-10-07',
    '2026-10-08',
    '2026-10-09',
    '2026-10-10',
    '2026-10-11',
  ])
  expect(weekOf('2026-10-11')).toEqual(weekDays(now))
  expect(weekDays(new Date(2026, 9, 5).getTime())[0]).toBe('2026-10-05')
  const weeks = pastWeeks(now)
  expect(weeks[0]).toBe('2026-10-05')
  expect(weeks.at(-1)).toBe('2026-09-07')
  expect(weeks).toHaveLength(5)
})

test('later days stay locked until they open', () => {
  const now = new Date(2026, 9, 9, 15).getTime()
  expect(isOpen('2026-10-09', now)).toBe(true)
  expect(isOpen('2026-10-05', now)).toBe(true)
  expect(isOpen('2026-10-10', now)).toBe(false)
  expect(isOpen('2026-10-10', new Date(2026, 9, 10, 0, 1).getTime())).toBe(true)
})

test('shuffles are seeded: the same every time, and a real reordering', () => {
  const items = Array.from({ length: 12 }, (_, i) => i)
  expect(shuffle(items, 5)).toEqual(shuffle(items, 5))
  expect(shuffle(items, 5)).not.toEqual(shuffle(items, 6))
  expect([...shuffle(items, 5)].sort((a, b) => a - b)).toEqual(items)
})

test('cue words that give the order away are stripped from the steps', () => {
  expect(withoutCue('Lead with the answer')).toBe('The answer')
  expect(withoutCue('Close with the takeaway')).toBe('The takeaway')
  expect(withoutCue('Then walk through the bridge')).toBe('Walk through the bridge')
  expect(withoutCue('Add that it depends on the cost of capital')).toBe(
    'It depends on the cost of capital',
  )
  expect(withoutCue('Income statement first: pre-tax income down $10.')).toBe(
    'Income statement: pre-tax income down $10.',
  )
  expect(withoutCue('Balance sheet last: it balances.')).toBe('Balance sheet: it balances.')
  expect(withoutCue('State the formula')).toBe('State the formula')
})

test('Order Up: three framework questions a day from the role’s always-asked, each step set shuffled', () => {
  for (const role of ROLES) {
    const day = orderUpFor(role, 12, all)
    expect(day).toHaveLength(3)
    expect(orderUpFor(role, 12, all).map((r) => r.question.id)).toEqual(
      day.map((r) => r.question.id),
    )
    for (const r of day) {
      expect(askTierOf(role, r.question)).toBe('always')
      expect(r.steps.length).toBeGreaterThanOrEqual(3)
      // Steps stay different once the cues are gone, so each can be placed by its text
      expect(new Set(r.steps).size).toBe(r.steps.length)
      expect([...r.shuffled].sort()).toEqual([...r.steps].sort())
      expect(r.shuffled).not.toEqual(r.steps)
      expect(r.framework).toBe(r.question.framework)
    }
  }
  const ids = (d: number) => orderUpFor(ROLES[0], d, all).map((r) => r.question.id)
  expect(ids(1)).not.toEqual(ids(2))
  // Without questions there is nothing to play, rather than a crash
  expect(orderUpFor(ROLES[0], 1, [])).toEqual([])
})
