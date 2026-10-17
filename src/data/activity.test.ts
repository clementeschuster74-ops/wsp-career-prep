import { expect, test } from 'vitest'
import {
  activityByDay,
  dayKey,
  nextDay,
  practiceByTopic,
  practiceStats,
  practiceDays,
  practiceThisWeek,
  scoreByWeek,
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

test('counts every answer and concept on its day', () => {
  const days = activityByDay(progress)
  expect(days.get(dayKey(daysAgo(0)))).toEqual({ answered: 1, concepts: 0 })
  expect(days.get(dayKey(daysAgo(1)))).toEqual({ answered: 1, concepts: 1 })
  expect(days.get(dayKey(daysAgo(40)))).toEqual({ answered: 1, concepts: 0 })
})

test('stats follow the range; the streak runs back from today', () => {
  const week = practiceStats(progress, 7, now)
  expect(week).toMatchObject({ answered: 2, concepts: 1, activeDays: 2, streak: 2, sinceLast: 0 })
  expect(practiceStats(progress, null, now)).toMatchObject({ answered: 3, concepts: 1 })
})

test('practice by topic, most practiced first', () => {
  expect(practiceByTopic(progress, 7, now)).toEqual([
    { topic: 'Accounting', total: 3, answered: 2, concepts: 1 },
  ])
})

test('this week counts from Sunday; the score trend averages each week', () => {
  // 2026-10-09 is a Friday, so both recent days (Thursday, Friday) fall in this week.
  expect(practiceThisWeek(progress, now)).toBe(3)
  const weeks = scoreByWeek(progress, 12, now)
  expect(weeks).toHaveLength(12)
  expect(weeks.at(-1)).toMatchObject({ answers: 2, average: 7.5 })
  expect(weeks.at(-2)).toMatchObject({ answers: 0, average: null })
})

// A narrow card shows days 182 to 363 (26 weeks), today being 363.
test('practice grid keys stay within the days shown', () => {
  expect(nextDay('ArrowLeft', 185, 182, 363)).toBe(185) // the oldest week shown: no further
  expect(nextDay('ArrowLeft', 196, 182, 363)).toBe(189)
  expect(nextDay('ArrowUp', 182, 182, 363)).toBe(182)
  expect(nextDay('ArrowRight', 360, 182, 363)).toBe(363) // past today: today
  expect(nextDay('ArrowDown', 363, 182, 363)).toBe(363)
  expect(nextDay('Home', 300, 182, 363)).toBe(182)
  expect(nextDay('End', 200, 182, 363)).toBe(363)
  expect(nextDay('a', 200, 182, 363)).toBeNull()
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
