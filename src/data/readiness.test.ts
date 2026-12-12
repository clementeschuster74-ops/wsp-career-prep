import { expect, test } from 'vitest'
import { MOCKS, milestones } from './behavioral'
import { BEHAVIORAL_CHAPTER, ROLES } from './curriculum'
import type { DrillRecord, MockInterview, Progress } from './progress'
import { GOAL_AVERAGE, LEVELS, readiness, reportCard, topicGrade } from './readiness'
import { askTierOf, yourList } from './relevance'
import { questionByNumber, TOPIC_QUESTIONS } from './questionIndex'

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
const t = yourList(ib).find((t) => t.topic === 'Accounting')!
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

test('with them practiced, the next step is raising the average, Shaky first', () => {
  // 3 is Shaky, 8 Almost There
  const drills = Object.fromEntries(core.map((x, i) => [x.id, scored(i < 2 ? 3 : 8)]))
  const g = topicGrade(t, drills)
  expect(g.toGoal.more).toBe(0)
  expect(g.toGoal.needsStrength).toBe(true)
  expect(g.low).toHaveLength(2)
  expect(g.mid).toHaveLength(core.length - 2)
})

test('a Shaky always-asked question holds back the top level, even with a high average', () => {
  const drills = { ...all(core, 10), [t.always[0].id]: scored(4) }
  const g = topicGrade(t, drills)
  expect(g.strength).toBeGreaterThanOrEqual(GOAL_AVERAGE)
  expect(g.toGoal.alwaysLow).toBe(1)
  expect(g.toGoal.needsStrength).toBe(true)
  expect(g.done).toBe(false)
})

test('90% of the usually-asked is enough', () => {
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

test('rarely-asked questions are extra practice: they never change a grade', () => {
  const rarely = TOPIC_QUESTIONS.Accounting.filter((x) => askTierOf(ib, x) === 'sometimes')
  expect(rarely.length).toBeGreaterThan(0)
  const strong = all(core, 10)
  // The top level needs nothing from them, and practicing them adds nothing
  expect(topicGrade(t, strong).done).toBe(true)
  expect(topicGrade(t, { ...strong, ...all(rarely, 3) })).toEqual(topicGrade(t, strong))
})

test('the whole card measures the technical always- and usually-asked questions on the list', () => {
  const card = reportCard(ib, {})
  // 209 on the list, 22 of them behavioral
  expect(card.overall.total).toBe(187)
  expect(card.topics.map((x) => x.topic)).toEqual(
    yourList(ib)
      .map((x) => x.topic)
      .filter((x) => x !== BEHAVIORAL_CHAPTER),
  )
})

const blank = { drills: {}, mocks: {} } as unknown as Progress
const behavioral = TOPIC_QUESTIONS[BEHAVIORAL_CHAPTER]

test('Behavioral questions never move the Technical level', () => {
  const drills = all(behavioral, 10)
  for (const role of ROLES) {
    expect(reportCard(role, {}).topics.map((x) => x.topic)).not.toContain(BEHAVIORAL_CHAPTER)
    expect(reportCard(role, drills)).toEqual(reportCard(role, {}))
  }
  expect(readiness(ib, { ...blank, drills }).technical).toEqual(readiness(ib, blank).technical)
})

// Progress with every technical question on the role's list nailed, every milestone question
// nailed, and (optionally) the three mocks passed.
const passedMock = (mix: string, extra = {}) =>
  ({
    id: mix,
    role: ib,
    setup: {
      mix,
      topics: [],
      source: 'all',
      difficulty: 'adaptive',
      length: 'interview',
      ...extra,
    },
    startedAt: 1,
    updatedAt: 1,
    done: true,
    target: 'standard',
    rounds: [
      {
        turns: [],
        answers: Array.from({ length: 4 }, () => ({
          number: 'ACC-1',
          asked: '',
          score: 10,
          takeaway: '',
        })),
      },
    ],
  }) as unknown as MockInterview
const mocks = {
  a: passedMock('behavioral'),
  b: passedMock('technical'),
  c: passedMock('full', { difficulty: 'advanced' }),
}
const technicalDone = all(
  yourList(ib)
    .filter((x) => x.topic !== BEHAVIORAL_CHAPTER)
    .flatMap((x) => [...x.always, ...x.usually]),
  10,
)
const behavioralDone = Object.fromEntries(
  milestones(ib, blank).flatMap((m) =>
    m.number ? [[questionByNumber(m.number)!.id, scored(10)]] : [],
  ),
)

test('readiness is Technical plus the Behavioral milestones, ready only with both', () => {
  const r = readiness(ib, blank)
  expect(r.ready).toBe(false)
  expect(r.technical.done).toBe(false)
  expect(r.technical.goalProgress).toBe(0)
  expect(r.behavioral).toMatchObject({ done: 0, total: milestones(ib, blank).length })
  expect(Object.keys(r.mocks)).toEqual([...MOCKS])
  expect(Object.values(r.mocks).some((m) => m.passed)).toBe(false)

  // Technical alone, or Behavioral alone, is not ready
  const technicalOnly = readiness(ib, { ...blank, drills: technicalDone })
  expect(technicalOnly.technical.level).toBe('Managing Director')
  expect(technicalOnly.ready).toBe(false)
  const behavioralOnly = readiness(ib, { ...blank, drills: behavioralDone, mocks })
  expect(behavioralOnly.behavioral.done).toBe(behavioralOnly.behavioral.total)
  expect(behavioralOnly.ready).toBe(false)

  // Behavioral missing just one mock is still not ready
  const drills = { ...technicalDone, ...behavioralDone }
  expect(readiness(ib, { ...blank, drills, mocks: { a: mocks.a, b: mocks.b } }).ready).toBe(false)
  const ready = readiness(ib, { ...blank, drills, mocks })
  expect(ready.mocks.final.passed).toBe(true)
  expect(ready.ready).toBe(true)
  // Asked again about the same progress (Home, the student model and the achievements each ask),
  // it is the answer already worked out; progress saved since is measured anew, as above.
  expect(readiness(ib, blank)).toBe(readiness(ib, blank))
})
