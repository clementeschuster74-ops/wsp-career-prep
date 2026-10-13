import { expect, test } from 'vitest'
import type { DrillRecord } from './progress'
import { GOAL_AVERAGE, LEVELS, reportCard, topicGrade } from './readiness'
import { yourList } from './relevance'

// A drill whose latest attempt scored `hits` out of 10 key points.
const scored = (hits: number): DrillRecord => ({
  verdict: 'almost',
  at: 1,
  attempts: [
    {
      at: 1,
      verdict: 'almost',
      points: Array.from({ length: 10 }, (_, i) => (i < hits ? 'hit' : 'missed')),
    },
  ],
})
const ib = 'Investment Banking'
const accounting = (depth: 'focused' | 'comprehensive') =>
  yourList(ib, depth).find((t) => t.topic === 'Accounting')!
const t = accounting('focused')
const core = [...t.always, ...t.usually]
const usuallyNeeded = Math.ceil(0.9 * t.usually.length)
const all = (xs: { id: string }[], hits: number) =>
  Object.fromEntries(xs.map((x) => [x.id, scored(hits)]))

test('Report Card milestones use the finance career ladder; the goal average is 8.5', () => {
  expect(LEVELS).toEqual(['Intern', 'Analyst', 'Associate', 'Managing Director'])
  expect(GOAL_AVERAGE).toBe(8.5)
})

test('the goal is Managing Director: every always-asked question and 90% of the usually-asked', () => {
  const g = topicGrade(t, {})
  expect(g.done).toBe(false)
  expect(g.total).toBe(core.length)
  expect(g.toGoal.more).toBe(t.always.length + usuallyNeeded)
  expect(g.goalProgress).toBe(0)
})

test('with them practiced, the next step is raising the average, worst first', () => {
  const drills = Object.fromEntries(core.map((x, i) => [x.id, scored(i < 2 ? 3 : 6)]))
  const g = topicGrade(t, drills)
  expect(g.toGoal.more).toBe(0)
  expect(g.toGoal.needsStrength).toBe(true)
  expect(g.low).toHaveLength(2)
  expect(g.mid).toHaveLength(core.length - 2)
})

test('an always-asked question under 5 holds back the top level, even with a high average', () => {
  const drills = { ...all(core, 10), [t.always[0].id]: scored(4) }
  const g = topicGrade(t, drills)
  expect(g.strength).toBeGreaterThanOrEqual(GOAL_AVERAGE)
  expect(g.toGoal.alwaysLow).toBe(1)
  expect(g.toGoal.needsStrength).toBe(true)
  expect(g.done).toBe(false)
})

test('90% of the usually-asked is enough at Focused depth', () => {
  const drills = { ...all(t.always, 10), ...all(t.usually.slice(0, usuallyNeeded), 9) }
  const g = topicGrade(t, drills)
  expect(g.toGoal.more).toBe(0)
  expect(g.level).toBe('Managing Director')
  expect(g.done).toBe(true)
  expect(g.goalProgress).toBe(1)
  // One short of 90% isn't
  const short = { ...all(t.always, 10), ...all(t.usually.slice(0, usuallyNeeded - 1), 9) }
  expect(topicGrade(t, short).toGoal.more).toBe(1)
  expect(topicGrade(t, short).level).toBe('Associate')
})

test('at Comprehensive depth the top level also takes a quarter of the sometimes-asked', () => {
  const wide = accounting('comprehensive')
  expect(wide.sometimes.length).toBeGreaterThan(0)
  const strong = all(core, 10)
  const g = topicGrade(wide, strong)
  expect(g.toGoal.extraMore).toBe(Math.ceil(wide.sometimes.length / 4))
  expect(g.done).toBe(false)
  const done = topicGrade(wide, { ...strong, ...all(wide.sometimes, 10) })
  expect(done.level).toBe('Managing Director')
  expect(done.done).toBe(true)
})

test('the whole card measures the always- and usually-asked questions on the list', () => {
  const card = reportCard(ib, 'focused', {})
  expect(card.overall.total).toBe(315)
  expect(card.topics.map((x) => x.topic)).toEqual(yourList(ib, 'focused').map((x) => x.topic))
  expect(card.topics.every((x) => x.graded)).toBe(true)
})
