import { expect, test } from 'vitest'
import {
  dayKey,
  flameStage,
  practiceStats,
  practiceDays,
  practiceThisWeek,
  scoreByWeek,
  streakState,
  streaks,
} from './activity'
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
    mocks: {
      m: { done: true, updatedAt: daysAgo(2), rounds: [{ answers: [{ score: 6 }] }] },
      // Ended before any answer: not practice
      empty: { done: true, updatedAt: daysAgo(5), rounds: [{ answers: [] }] },
    },
    games: { 'order-up:2026-10-06': { at: daysAgo(3), solved: true, mistakes: 0 } },
  } as unknown as Progress
  expect([...practiceDays(extra)].sort()).toEqual(
    ['2026-10-06', '2026-10-07', '2026-10-08', '2026-10-09'].concat(['2026-08-30']).sort(),
  )
  expect(practiceStats(extra, 7, now).streak).toBe(4)
  expect(practiceStats(progress, 7, now).streak).toBe(2)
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

test('the fire steps up every ten days in a row, up to a hundred', () => {
  expect([0, 1, 9, 10, 19, 20, 99, 100, 365].map(flameStage)).toEqual([
    0, 1, 1, 2, 2, 3, 10, 11, 11,
  ])
})

test('days counted as practice happened stay when the attempts that showed them are gone', () => {
  // Question A drilled on day 1 and days 3 to 9, question B only on day 2. A keeps its last six
  // attempts (days 4 to 9), so the timestamps alone lose days 1 to 3.
  const day = (n: number) => new Date(2026, 9, n, 10).getTime()
  const attempt = (n: number) => ({ at: day(n), verdict: 'ready', points: ['hit'] })
  const counted = Object.fromEntries(
    [1, 2, 3, 4, 5, 6, 7, 8, 9].map((n) => [dayKey(day(n)), { answered: 1, concepts: 0 }]),
  )
  const p = {
    ...progress,
    drills: {
      a: { verdict: 'ready', at: day(9), attempts: [4, 5, 6, 7, 8, 9].map(attempt) },
      b: { verdict: 'ready', at: day(2), attempts: [attempt(2)] },
    },
    sessions: {},
    activity: counted,
  } as unknown as Progress
  expect(streaks(practiceDays({ ...p, activity: undefined }), day(9)).current).toBe(6)
  expect(streaks(practiceDays(p), day(9)).current).toBe(9)
  expect(practiceStats(p, null, day(9))).toMatchObject({ answered: 9, activeDays: 9 })
  // Each day takes the larger count: three answers seen today, one counted
  const busy = {
    ...p,
    drills: { a: { verdict: 'ready', at: day(9), attempts: [9, 9, 9].map(attempt) } },
  } as unknown as Progress
  expect(practiceStats(busy, 1, day(9)).answered).toBe(3)
})

test('checking a concept again later does not erase the day it was first checked', () => {
  const day = (n: number) => new Date(2026, 9, n, 10).getTime()
  const p = {
    ...progress,
    drills: {},
    // The concept checked on day 1, then again on day 5: only day 5 is left on it
    sessions: { lesson: { concept: { status: 'understood', at: day(5) } } },
    activity: {
      [dayKey(day(1))]: { answered: 0, concepts: 1 },
      [dayKey(day(5))]: { answered: 0, concepts: 1 },
    },
  } as unknown as Progress
  expect([...practiceDays(p)].sort()).toEqual([dayKey(day(1)), dayKey(day(5))])
  expect(practiceStats(p, null, day(5))).toMatchObject({ concepts: 2, activeDays: 2 })
  // A stored day with nothing in it isn't a practice day
  const none = { ...p, activity: { [dayKey(day(3))]: { answered: 0, concepts: 0 } } }
  expect(practiceDays(none).has(dayKey(day(3)))).toBe(false)
})
