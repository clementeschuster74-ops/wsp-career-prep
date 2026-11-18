import { expect, test } from 'vitest'
import { badgeStatus, badgesFor, newlyEarned } from './badges'
import { BEHAVIORAL_CHAPTER } from './curriculum'
import type { DrillRecord, MockInterview, Progress } from './progress'
import { questionByNumber } from './questions'
import { yourList } from './relevance'

const blank: Progress = {
  starred: {},
  tags: {},
  drills: {},
  focus: {},
  sessions: {},
  conversations: {},
  mocks: {},
  notes: {},
  mine: {},
  sets: {},
  log: [],
  badges: {},
  games: {},
}
// A question drilled with these scores out of 4 key points, oldest first.
const drilled = (hits: number[]): DrillRecord => ({
  verdict: 'almost',
  at: 1,
  attempts: hits.map((h, i) => ({
    at: i + 1,
    verdict: 'almost' as const,
    points: [0, 1, 2, 3].map((k) => (k < h ? ('hit' as const) : ('missed' as const))),
  })),
})
const IB = 'Investment Banking'
const nailed = (xs: { id: string }[]) => Object.fromEntries(xs.map((x) => [x.id, drilled([4])]))
const ids = (p: Progress, role: Parameters<typeof newlyEarned>[1] = IB) => newlyEarned(p, role)

test('nothing done: no badges', () => {
  expect(ids(blank)).toEqual([])
})

test('a first drill, a first Nailed It, and a Shaky to Nailed comeback', () => {
  const p = {
    ...blank,
    drills: {
      [questionByNumber('ACC-1')!.id]: drilled([1, 4]),
      [questionByNumber('ACC-2')!.id]: drilled([3]),
    },
  }
  const earned = ids(p)
  expect(earned).toEqual(expect.arrayContaining(['first-drill', 'first-nailed', 'comeback']))
  expect(earned).not.toContain('nailed-10')
  // Progress toward a count badge
  const ten = badgeStatus(p, IB).find((b) => b.id === 'nailed-10')!
  expect([ten.have, ten.need]).toEqual([1, 10])
  // Once recorded, a badge isn't newly earned again, and it keeps its time
  const recorded = { ...p, badges: { 'first-drill': { at: 5 } } }
  expect(ids(recorded)).not.toContain('first-drill')
  expect(badgeStatus(recorded, IB).find((b) => b.id === 'first-drill')).toMatchObject({
    earned: true,
    at: 5,
  })
})

test('a recorded badge stays earned when its check no longer passes', () => {
  const kept = badgeStatus({ ...blank, badges: { 'nailed-50': { at: 9 } } }, IB).find(
    (b) => b.id === 'nailed-50',
  )
  expect(kept).toMatchObject({ earned: true, at: 9, have: 0, need: 50 })
})

test('streaks count practice, finished mocks and finished games on consecutive days', () => {
  const now = new Date(2026, 9, 8, 9).getTime()
  const at = (day: number) => new Date(2026, 9, day, 10).getTime()
  const mock = {
    done: true,
    updatedAt: at(6),
    rounds: [{ turns: [], answers: [{ score: 6 }] }],
    setup: {},
  } as unknown as MockInterview
  const p: Progress = {
    ...blank,
    drills: {
      [questionByNumber('ACC-1')!.id]: {
        ...drilled([4]),
        attempts: [{ ...drilled([4]).attempts![0], at: at(5) }],
      },
    },
    mocks: { m: mock },
    games: { 'group-it:2026-10-07': { at: at(7), solved: true, mistakes: 0 } },
  }
  const streak = (n: number) => badgeStatus(p, IB, now).find((b) => b.id === `streak-${n}`)!
  expect([streak(3).earned, streak(7).have]).toEqual([true, 3])
  expect(streak(7).earned).toBe(false)
  // Today not being active yet doesn't break the run, but a missed day does
  const gap = { ...p, games: {} }
  expect(badgeStatus(gap, IB, now).find((b) => b.id === 'streak-3')!.earned).toBe(false)
})

test('game badges: first teaser, a perfect puzzle, seven days in a row, twenty-five finished', () => {
  const game = (day: number, mistakes = 1) => [
    `group-it:2026-09-${String(day).padStart(2, '0')}`,
    { at: new Date(2026, 8, day, 10).getTime(), solved: true, mistakes },
  ]
  const week = Object.fromEntries([1, 2, 3, 4, 5, 6, 7].map((d) => game(d)))
  const now = new Date(2026, 8, 8).getTime()
  const status = (games: Progress['games']) =>
    Object.fromEntries(badgeStatus({ ...blank, games }, IB, now).map((b) => [b.id, b]))
  expect(status({})['first-game'].earned).toBe(false)
  const some = status(week)
  expect([some['first-game'].earned, some['perfect-puzzle'].earned]).toEqual([true, false])
  expect(some['daily-puzzler'].earned).toBe(true)
  expect(some['games-25']).toMatchObject({ earned: false, have: 7, need: 25 })
  expect(status(Object.fromEntries([game(1, 0)]))['perfect-puzzle'].earned).toBe(true)
})

test('readiness badges are for the role: halfway, Technical 100%, complete', () => {
  const list = yourList(IB).filter((t) => t.topic !== BEHAVIORAL_CHAPTER)
  const everything = list.flatMap((t) => [...t.always, ...t.usually])
  const names = badgesFor(IB).map((b) => b.name)
  expect(names).toEqual(
    expect.arrayContaining(['IB Technical 50%', 'IB Technical 100%', 'IB Complete']),
  )
  expect(names.some((n) => n.includes('PE'))).toBe(false)

  expect(ids(blank)).not.toContain('technical-half-ib')
  const done = { ...blank, drills: nailed(everything) }
  const earned = ids(done)
  expect(earned).toEqual(expect.arrayContaining(['technical-half-ib', 'technical-ready-ib']))
  // Behavioral milestones aren't done, so not ready; each category on the list is earned
  expect(earned).not.toContain('ready-ib')
  expect(earned).toContain('category-accounting')
  // Nailing the whole list is more than 10, 50 and 150 questions
  expect(earned).toEqual(expect.arrayContaining(['nailed-10', 'nailed-50', 'nailed-150']))
})

test('after changing role, the earlier role’s earned badges stay and the new role’s appear', () => {
  const p = { ...blank, badges: { 'technical-ready-ib': { at: 3 } } }
  const pe = badgeStatus(p, 'Private Equity').map((b) => b.id)
  expect(pe).toEqual(expect.arrayContaining(['technical-half-pe', 'technical-ready-ib']))
  expect(pe).not.toContain('technical-half-ib')
  expect(badgeStatus(p, 'Private Equity').find((b) => b.id === 'technical-ready-ib')).toMatchObject(
    {
      earned: true,
      at: 3,
    },
  )
})

test('Superday Survivor and Flawless Mock come from finished mocks', () => {
  const mock = (extra: object, scores: number[]) =>
    ({
      id: 'm',
      role: IB,
      setup: {
        mix: 'full',
        topics: [],
        source: 'all',
        difficulty: 'advanced',
        length: 'superday',
        ...extra,
      },
      startedAt: 1,
      updatedAt: 1,
      done: true,
      target: 'standard',
      rounds: [
        {
          turns: [],
          answers: scores.map((score) => ({ number: 'ACC-1', asked: '', score, takeaway: '' })),
        },
      ],
    }) as unknown as MockInterview
  const earned = ids({ ...blank, mocks: { m: mock({}, [10, 10, 10, 10]) } })
  expect(earned).toEqual(expect.arrayContaining(['first-mock', 'superday', 'flawless-mock']))
  const short = ids({
    ...blank,
    mocks: {
      m: mock({ mix: 'technical', length: 'quick', difficulty: 'adaptive' }, [10, 9, 10, 10]),
    },
  })
  expect(short).toContain('first-mock')
  expect(short).not.toContain('superday')
  expect(short).not.toContain('flawless-mock')
  // Ended before any answer: nothing earned
  const empty = ids({ ...blank, mocks: { m: mock({}, []) } })
  expect(empty).not.toContain('first-mock')
  expect(empty).not.toContain('superday')
  const days = badgeStatus({ ...blank, mocks: { m: mock({}, []) } }, IB, 1).find(
    (b) => b.id === 'streak-3',
  )!
  expect(days.have).toBe(0)
})

test('7-Day Puzzler counts the days played, not the puzzles’ dates', () => {
  const played = (day: number, puzzle: string) => [
    `group-it:${puzzle}`,
    { at: new Date(2026, 8, day, 10).getTime(), solved: true, mistakes: 1 },
  ]
  // Seven old puzzles caught up in one day is one day played
  const oneDay = Object.fromEntries([1, 2, 3, 4, 5, 6, 7].map((d) => played(10, `2026-09-0${d}`)))
  const now = new Date(2026, 8, 11).getTime()
  const puzzler = (games: Progress['games']) =>
    badgeStatus({ ...blank, games }, IB, now).find((b) => b.id === 'daily-puzzler')!
  expect(puzzler(oneDay)).toMatchObject({ earned: false, have: 1 })
  // Seven days in a row, each on a puzzle from a month apart
  const week = Object.fromEntries(
    [3, 4, 5, 6, 7, 8, 9].map((d, i) => played(d, `2026-0${i + 1}-15`)),
  )
  expect(puzzler(week).earned).toBe(true)
})
