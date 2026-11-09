import { expect, test } from 'vitest'
import {
  practiceStats,
  practiceDays,
  practiceThisWeek,
  scoreByWeek,
  streakState,
  streaks,
} from './activity'
import { dayKey } from './dayKey'
import type { Progress } from './progress'
import { questionByNumber } from './questions'

const acc1 = questionByNumber('ACC-1')!

const now = new Date(2026, 9, 9, 12).getTime()
const daysAgo = (n: number, hour = 9) => new Date(2026, 9, 9 - n, hour).getTime()

const progress = {
  starred: {},
  tags: {},
  focus: {},
  conversations: {},
  drills: {
    [acc1.id]: {
      verdict: 'ready',
      at: daysAgo(0),
      attempts: [
        { at: daysAgo(1), verdict: 'almost', points: ['hit', 'miss'] },
        { at: daysAgo(0), verdict: 'ready', points: ['hit', 'hit'] },
      ],
    },
    'VAL-2': { verdict: 'almost', at: daysAgo(40) },
  },
  sessions: { [acc1.lesson]: { 'cash-flow': { status: 'understood', at: daysAgo(1) } } },
  mocks: {},
  games: {},
} as unknown as Progress

test('stats follow the range; the streak runs back from today', () => {
  const week = practiceStats(progress, 7, now)
  expect(week).toMatchObject({ answered: 2, concepts: 1, activeDays: 2, streak: 2, sinceLast: 0 })
  expect(practiceStats(progress, null, now)).toMatchObject({ answered: 3, concepts: 1 })
})

test('this week counts from Sunday; the score trend averages each week', () => {
  // 2026-10-09 is a Friday, so both recent days (Thursday, Friday) fall in this week.
  expect(practiceThisWeek(progress, now)).toBe(3)
  const weeks = scoreByWeek(progress, 12, now)
  expect(weeks).toHaveLength(12)
  expect(weeks.at(-1)).toMatchObject({ answers: 2, average: 7.5 })
  expect(weeks.at(-2)).toMatchObject({ answers: 0, average: null })
})

test('streaks run back from today, or from yesterday while today has none, and keep the longest', () => {
  const days = new Set(['2026-10-01', '2026-10-05', '2026-10-06', '2026-10-07', '2026-10-09'])
  expect(streaks(days, new Date(2026, 9, 8, 9).getTime())).toEqual({ current: 3, longest: 3 })
  expect(streaks(days, new Date(2026, 9, 9, 9).getTime())).toEqual({ current: 1, longest: 3 })
  expect(streaks(days, new Date(2026, 9, 12, 9).getTime())).toEqual({ current: 0, longest: 3 })
  // Days after today don't count
  expect(streaks(new Set(['2026-10-10', '2026-10-11']), now)).toEqual({ current: 0, longest: 0 })
})

test('streak days are calendar days, across a daylight-saving change', () => {
  // US clocks go back on 2026-11-01 (a 25-hour day) and forward on 2026-03-08 (23 hours)
  const fall = new Set(['2026-10-31', '2026-11-01', '2026-11-02'])
  expect(streaks(fall, new Date(2026, 10, 2, 0, 30).getTime()).current).toBe(3)
  const spring = new Set(['2026-03-07', '2026-03-08', '2026-03-09'])
  expect(streaks(spring, new Date(2026, 2, 9, 0, 30).getTime())).toEqual({ current: 3, longest: 3 })
})

test('a finished mock or daily game is a practice day, and counts toward the stats streak', () => {
  const extra = {
    ...progress,
    mocks: { m: { done: true, updatedAt: daysAgo(2), rounds: [] } },
    games: { 'order-up:2026-10-06': { at: daysAgo(3), solved: true, mistakes: 0 } },
  } as unknown as Progress
  expect([...practiceDays(extra)].sort()).toEqual(
    ['2026-10-06', '2026-10-07', '2026-10-08', '2026-10-09'].concat(['2026-08-30']).sort(),
  )
  expect(practiceStats(extra, 7, now).streak).toBe(4)
  expect(practiceStats(progress, 7, now).streak).toBe(2)
})

test('active days and the time since the last practice count the days practiced, as the streak does', () => {
  // Practice that left no attempts behind (days saved as they happened, a finished mock, a daily
  // game), an answer today, and days after today, which don't count yet
  const p = {
    ...progress,
    drills: {
      [acc1.id]: {
        verdict: 'ready',
        at: daysAgo(0),
        attempts: [{ at: daysAgo(0), verdict: 'ready', points: ['hit'] }],
      },
    },
    sessions: {},
    mocks: { m: { done: true, updatedAt: daysAgo(2), rounds: [] } },
    games: { 'order-up:2026-10-06': { at: daysAgo(3), solved: true, mistakes: 0 } },
    days: { '2026-10-08': true, '2026-10-02': true, '2026-10-10': true, '2026-10-20': true },
  } as unknown as Progress
  // The last 7 days begin on the 3rd: the 6th to the 9th were practiced
  expect(practiceStats(p, 7, now)).toMatchObject({ activeDays: 4, streak: 4, sinceLast: 0 })
  expect(practiceStats(p, null, now)).toMatchObject({ activeDays: 5, streak: 4 })
  // Three days on, the 10th has come and nothing since
  const later = new Date(2026, 9, 12, 12).getTime()
  expect(practiceStats(p, 7, later)).toMatchObject({ activeDays: 5, streak: 0, sinceLast: 2 })
})

test('a week in a row earns a streak freeze, and a missed day spends it so the run carries on', () => {
  const run = (from: number, n: number) =>
    Array.from({ length: n }, (_, i) => dayKey(new Date(2026, 9, from + i, 9).getTime()))
  // Oct 1-7 practiced (a freeze earned), Oct 8 missed (spent), Oct 9-10 practiced
  const days = new Set([...run(1, 7), ...run(9, 2)])
  const at = new Date(2026, 9, 10, 12).getTime()
  const state = streakState(days, at)
  expect(state).toMatchObject({ current: 9, longest: 9, freezes: 0, toNext: 5 })
  expect([...state.frozen]).toEqual(['2026-10-08'])
  // Two missed days with one freeze: the second breaks it
  expect(streakState(new Set([...run(1, 7), ...run(10, 1)]), at).current).toBe(1)
  // At most two held, and none to earn while holding them
  expect(streakState(new Set(run(1, 21)), new Date(2026, 9, 21, 12).getTime())).toMatchObject({
    freezes: 2,
    toNext: 0,
  })
  // Plain runs (the daily puzzle) never freeze
  expect(streaks(days, at, false)).toEqual({ current: 2, longest: 7 })
})
