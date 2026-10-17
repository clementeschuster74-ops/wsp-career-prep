import { selectTest, testItems, TEST_SIZE } from './placement'
import { planRequest, rulePlan } from './plan'
import { checkPlan, weeksUntil, type PlanRequest } from './planSchema'
import type { DrillRecord, Placement, Progress } from './progress'
import { chapterOf, questionById, TOPIC_QUESTIONS } from './questions'
import { listQuestions, tierOf, yourList, yourListFlat } from './relevance'
import quick from 'virtual:wsp-data/placement'

// Every placement file: the labels must cover the catalog exactly once, with valid timings.
const placementFiles = import.meta.glob<Record<string, { quick: boolean; seconds: number }>>(
  './placement/*.json',
  { eager: true, import: 'default' },
)

const ROLE = 'Investment Banking'
const wrong = (at: number): DrillRecord => ({
  verdict: 'needs-work',
  at,
  attempts: [{ at, verdict: 'needs-work', points: ['missed', 'missed', 'missed'] }],
})

describe('placement test', () => {
  const ids = selectTest(ROLE, {})
  const questions = ids.map((id) => questionById(id)!)

  it('picks 50 different questions from the role list, spread across its topics', () => {
    expect(ids).toHaveLength(TEST_SIZE)
    expect(new Set(ids).size).toBe(TEST_SIZE)
    const list = new Set(yourListFlat(ROLE, 'focused').map((x) => x.id))
    expect(ids.every((id) => list.has(id))).toBe(true)
    const perTopic = new Map<string, number>()
    for (const x of questions) perTopic.set(chapterOf(x), (perTopic.get(chapterOf(x)) ?? 0) + 1)
    // At least 2 from every topic, or all it has when it has fewer quick ones on the list
    for (const t of yourList(ROLE, 'focused')) {
      const room = listQuestions(t).filter((x) => quick.includes(x.number)).length
      if (room) expect(perTopic.get(t.topic)).toBeGreaterThanOrEqual(Math.min(2, room))
    }
    // About two thirds always-asked within a topic, or every quick always-asked one it has
    const always = (x: { number: string }) =>
      quick.includes(x.number) &&
      tierOf(ROLE, 'focused', x as (typeof questions)[number]) === 'always'
    for (const t of yourList(ROLE, 'focused')) {
      const picked = questions.filter((x) => chapterOf(x) === t.topic)
      const available = t.always.filter(always).length
      expect(picked.filter(always).length).toBeGreaterThanOrEqual(
        Math.min(available, Math.round((picked.length * 2) / 3)),
      )
    }
    // Topics take turns: the first round asks each topic once.
    expect(new Set(questions.slice(0, perTopic.size).map(chapterOf)).size).toBe(perTopic.size)
  })

  it('drops the rest of a topic after its first two answers are both wrong', () => {
    const test: Placement = { role: ROLE, items: ids, startedAt: 1, byRules: 0 }
    const topic = chapterOf(questions[0])
    const [a, b, ...rest] = questions.filter((x) => chapterOf(x) === topic)
    const items = testItems(test, { [a.id]: wrong(2), [b.id]: wrong(3) })
    const of = (id: string) => items.find((i) => i.question.id === id)!
    expect(of(a.id).result).toBe('wrong')
    expect(rest.every((x) => of(x.id).dropped)).toBe(true)
    expect(items.filter((i) => chapterOf(i.question) !== topic).some((i) => i.dropped)).toBe(false)
  })
})

describe('placement labels', () => {
  const labels = Object.values(placementFiles).flatMap((file) => Object.entries(file))
  const catalog = Object.values(TOPIC_QUESTIONS).flat()
  const numbers = new Set(catalog.map((x) => x.number))
  const count = new Map<string, number>()
  for (const [n] of labels) count.set(n, (count.get(n) ?? 0) + 1)

  it('labels every question in the catalog exactly once, and no other number', () => {
    expect([...numbers].filter((n) => count.get(n) !== 1)).toEqual([])
    expect(labels.map(([n]) => n).filter((n) => !numbers.has(n))).toEqual([])
  })

  it('times every label at 30, 60, 90, 120 or 180 seconds', () => {
    const allowed = [30, 60, 90, 120, 180]
    expect(labels.filter(([, { seconds }]) => !allowed.includes(seconds))).toEqual([])
  })
})

describe('study plan', () => {
  const progress: Progress = {
    starred: {},
    tags: {},
    drills: {},
    focus: {},
    notes: {},
    mine: {},
    sets: {},
    log: [],
    sessions: {},
    conversations: {},
    mocks: {},
  }
  const req: PlanRequest = planRequest(
    ROLE,
    { interviewDate: '2026-11-13', bank: '', weeklyGoal: 20 },
    progress,
    '2026-10-09',
  )

  it('plans by rules within the same checks the AI plan must pass', () => {
    const plan = rulePlan(req)
    expect(plan.weeks).toHaveLength(weeksUntil(req.today, req.interviewDate))
    expect(checkPlan(plan, req)).toEqual(plan)
  })

  it('rejects a plan with an unknown or repeated ID, the wrong weeks, or a week over the goal', () => {
    const plan = rulePlan(req)
    const [q1, q2] = req.questions.map((q) => q.number)
    const week = (questions: string[]) => ({ focus: 'Accounting', sessions: [], questions })
    const weeks = (first: ReturnType<typeof week>) => [first, ...plan.weeks.slice(1)]
    expect(checkPlan({ ...plan, weeks: weeks(week(['ACC-99999'])) }, req)).toBeNull()
    expect(checkPlan({ ...plan, weeks: weeks(week([q1, q1])) }, req)).toBeNull()
    expect(checkPlan({ ...plan, weeks: plan.weeks.slice(1) }, req)).toBeNull()
    expect(checkPlan({ ...plan, weeks: weeks(week(Array(21).fill(q2))) }, req)).toBeNull()
    expect(checkPlan({ ...plan, extra: true }, req)).toBeNull()
    // A usually-asked question a week before an always-asked one.
    const later = req.questions.find((q) => q.tier === 'usually')!.number
    const swapped = plan.weeks.map((w, i) => ({
      ...w,
      questions: i === 0 ? [later] : w.questions.filter((n) => n !== later),
    }))
    expect(checkPlan({ ...plan, weeks: swapped }, req)).toBeNull()
  })
})
