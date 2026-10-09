import { expect, test } from 'vitest'
import type { DrillRecord } from './progress'
import { LEVELS, topicGrade } from './readiness'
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
const must = yourList('Investment Banking').find((t) => t.topic === 'Accounting')!.mustKnow

test('Report Card milestones use the finance career ladder', () => {
  expect(LEVELS).toEqual(['Intern', 'Analyst', 'Associate', 'Managing Director'])
})

test('the goal is Managing Director: first practice the always-asked questions', () => {
  const g = topicGrade('Accounting', 'Investment Banking', {})
  expect(g.done).toBe(false)
  expect(g.toGoal.more).toBe(Math.ceil(0.85 * must.length))
  expect(g.goalProgress).toBe(0)
})

test('with them practiced, the next step is raising the average, worst first', () => {
  const drills = Object.fromEntries(must.map((x, i) => [x.id, scored(i < 2 ? 3 : 6)]))
  const g = topicGrade('Accounting', 'Investment Banking', drills)
  expect(g.toGoal.more).toBe(0)
  expect(g.toGoal.needsStrength).toBe(true)
  expect(g.low).toHaveLength(2)
  expect(g.mid).toHaveLength(must.length - 2)
})

test('then half the frequently-asked questions, then done', () => {
  const essential = yourList('Investment Banking').find((t) => t.topic === 'Accounting')!.essential
  const strong = Object.fromEntries(must.map((x) => [x.id, scored(10)]))
  const g = topicGrade('Accounting', 'Investment Banking', strong)
  expect(g.toGoal.needsStrength).toBe(false)
  expect(g.toGoal.extraMore).toBe(Math.ceil(essential.length / 2))
  expect(g.done).toBe(false)

  const all = { ...strong, ...Object.fromEntries(essential.map((x) => [x.id, scored(10)])) }
  const done = topicGrade('Accounting', 'Investment Banking', all)
  expect(done.level).toBe('Managing Director')
  expect(done.done).toBe(true)
  expect(done.goalProgress).toBe(1)
})

test("a topic that isn't graded starts at 0% to the goal, not partway", () => {
  // Brainteasers has no always-asked questions for Investment Banking, only frequently-asked ones.
  const g = topicGrade('Brainteasers', 'Investment Banking', {})
  expect(g.graded).toBe(false)
  expect(g.goalProgress).toBe(0)
})
