import { isQuick, selectTest, testItems, TEST_SIZE } from './placement'
import { MOCKS } from './behavioral'
import { planRequest, rulePlan } from './plan'
import {
  checkPlan,
  checkRequest,
  PLAN_MOCKS,
  weeksUntil,
  type PlanReply,
  type PlanRequest,
} from './planSchema'
import type { DrillRecord, Placement, Progress } from './progress'
import { chapterOf, questionById, questionByNumber, TOPIC_QUESTIONS } from './questions'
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

  it('knows the quick questions as the source labels them (sent as a 1 or 0 per question)', () => {
    const all = Object.values(TOPIC_QUESTIONS).flat()
    expect(all.filter(isQuick).map((x) => x.number)).toEqual(
      all.filter((x) => quick.includes(x.number)).map((x) => x.number),
    )
    expect(all.filter(isQuick).length).toBeGreaterThan(TEST_SIZE)
  })

  it('picks 50 different questions from the role list, spread across its topics', () => {
    expect(ids).toHaveLength(TEST_SIZE)
    expect(new Set(ids).size).toBe(TEST_SIZE)
    const list = new Set(yourListFlat(ROLE).map((x) => x.id))
    expect(ids.every((id) => list.has(id))).toBe(true)
    const perTopic = new Map<string, number>()
    for (const x of questions) perTopic.set(chapterOf(x), (perTopic.get(chapterOf(x)) ?? 0) + 1)
    // At least 2 from every topic, or all it has when it has fewer quick ones on the list
    for (const t of yourList(ROLE)) {
      const room = listQuestions(t).filter((x) => quick.includes(x.number)).length
      if (room) expect(perTopic.get(t.topic)).toBeGreaterThanOrEqual(Math.min(2, room))
    }
    // About two thirds always-asked within a topic, or every quick always-asked one it has
    const always = (x: { number: string }) =>
      quick.includes(x.number) && tierOf(ROLE, x as (typeof questions)[number]) === 'always'
    for (const t of yourList(ROLE)) {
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

  it("doesn't count answers given after the test ended", () => {
    const test: Placement = { role: ROLE, items: ids, startedAt: 1, finishedAt: 5, byRules: 0 }
    const items = testItems(test, { [ids[0]]: wrong(9) })
    expect(items[0].result).toBeNull()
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
    badges: {},
    games: {},
    sessions: {},
    conversations: {},
    mocks: {},
  }
  const goals = (weeklyGoal = 20, interviewDate = '2026-11-13') => ({
    interviewDate,
    bank: '',
    weeklyGoal,
  })
  const TODAY = '2026-10-09'
  const req: PlanRequest = planRequest(ROLE, goals(), progress, TODAY)
  const numbersOf = (stage: string) =>
    req.questions.filter((q) => q.stage === stage).map((q) => q.number)

  it('offers each path stage its questions and every mock not yet passed', () => {
    const stages = new Set(req.questions.map((q) => q.stage))
    expect([...stages].sort()).toEqual(['core', 'depth', 'stories', 'story'])
    expect(req.mocks).toEqual([...MOCKS])
    expect([...PLAN_MOCKS]).toEqual([...MOCKS])
    // Behavioral questions are on the plan only as Your Story or the Behavioral Stories.
    const behavioral = req.questions.filter((q) => q.topic.startsWith('Behavioral'))
    expect(behavioral.every((q) => q.stage === 'story' || q.stage === 'stories')).toBe(true)
    // Core and depth are the technical list's always- and often-asked questions.
    const technical = yourListFlat(ROLE).filter(
      (x) => chapterOf(x) !== 'Behavioral / Practical Judgment',
    )
    for (const q of req.questions.filter((q) => q.stage === 'core' || q.stage === 'depth')) {
      const x = technical.find((x) => x.number === q.number)!
      expect(tierOf(ROLE, x)).toBe(q.stage === 'core' ? 'always' : 'usually')
    }
    expect(new Set(req.questions.map((q) => q.number)).size).toBe(req.questions.length)
  })

  it('is a well-formed request, and one with a stage or mock it does not know is not', () => {
    expect(checkRequest(req)).toEqual(req)
    expect(checkRequest({ ...req, mocks: ['bogus'] })).toBeNull()
    expect(
      checkRequest({ ...req, questions: [{ ...req.questions[0], stage: 'always' }] }),
    ).toBeNull()
  })

  it('leaves out what is done: a story Nailed It, a technical question at 8+, a passed mock', () => {
    const [story] = numbersOf('story')
    const [core] = numbersOf('core')
    const id = (n: string) => questionByNumber(n)!.id
    const drill = (points: string[]): DrillRecord =>
      ({ verdict: 'ready', at: 1, attempts: [{ at: 1, verdict: 'ready', points }] }) as DrillRecord
    const nailed = (n: string) => drill((questionByNumber(n)!.keyPoints ?? []).map(() => 'hit'))
    const done = planRequest(
      ROLE,
      goals(),
      { ...progress, drills: { [id(story)]: nailed(story), [id(core)]: nailed(core) } },
      TODAY,
    )
    expect(done.questions.map((q) => q.number)).not.toContain(story)
    expect(done.questions.map((q) => q.number)).not.toContain(core)
    expect(done.questions).toHaveLength(req.questions.length - 2)
  })

  it('plans by rules within the same checks the AI plan must pass, for 1, 3 and 12 weeks', () => {
    for (const [weeklyGoal, date] of [
      [10, '2026-10-12'],
      [20, '2026-10-28'],
      [30, '2026-12-30'],
      [50, '2027-04-01'],
    ] as const) {
      const r = planRequest(ROLE, goals(weeklyGoal, date), progress, TODAY)
      const plan = rulePlan(r)
      expect(plan.weeks).toHaveLength(weeksUntil(r.today, r.interviewDate))
      expect(checkPlan(plan, r), `${weeklyGoal} a week to ${date}`).toEqual(plan)
    }
    const weeks = (n: number) => weeksUntil(TODAY, ['2026-10-12', '2026-10-28', '2026-12-30'][n])
    expect([weeks(0), weeks(1), weeks(2)]).toEqual([1, 3, 12])
    // Every mock is scheduled and the final round is last.
    const plan = rulePlan(req)
    expect(plan.weeks.flatMap((w) => w.mocks).sort()).toEqual([...MOCKS].sort())
    expect(plan.weeks.at(-1)!.mocks).toContain('final')
  })

  it('rejects a plan with an unknown or repeated ID, the wrong weeks, or a week over the goal', () => {
    const plan = rulePlan(req)
    const [q1, q2] = req.questions.map((q) => q.number)
    const week = (questions: string[]) => ({
      focus: 'Accounting',
      sessions: [],
      questions,
      mocks: [],
    })
    const weeks = (first: ReturnType<typeof week>) => [first, ...plan.weeks.slice(1)]
    expect(checkPlan({ ...plan, weeks: weeks(week(['ACC-99999'])) }, req)).toBeNull()
    expect(checkPlan({ ...plan, weeks: weeks(week([q1, q1])) }, req)).toBeNull()
    expect(checkPlan({ ...plan, weeks: plan.weeks.slice(1) }, req)).toBeNull()
    // 19 questions: over the goal's 18, which leaves two for sessions.
    expect(checkPlan({ ...plan, weeks: weeks(week(Array(19).fill(q2))) }, req)).toBeNull()
    expect(checkPlan({ ...plan, extra: true }, req)).toBeNull()
    // A week without its mocks list (an AI reply that skipped it).
    expect(
      checkPlan(
        {
          ...plan,
          weeks: plan.weeks.map((w) => ({
            focus: w.focus,
            sessions: w.sessions,
            questions: w.questions,
          })),
        },
        req,
      ),
    ).toBeNull()
  })

  // The same plan with these edits: a question or mock moved to a week, taken out of the rest.
  const moved = (edit: (weeks: PlanReply['weeks']) => void) => {
    const weeks = rulePlan(req).weeks.map((w) => ({
      ...w,
      questions: [...w.questions],
      mocks: [...w.mocks],
    }))
    edit(weeks)
    return checkPlan({ summary: 'Plan', weeks }, req)
  }
  const put = (weeks: PlanReply['weeks'], n: string, to: number) => {
    for (const w of weeks) w.questions = w.questions.filter((x) => x !== n)
    weeks[to].questions.push(n)
  }
  const putMock = (weeks: PlanReply['weeks'], k: (typeof MOCKS)[number], to: number) => {
    for (const w of weeks) w.mocks = w.mocks.filter((x) => x !== k)
    weeks[to].mocks.push(k)
  }

  it('rejects the path out of order', () => {
    expect(moved(() => {})).not.toBeNull()
    // A depth question before a core one.
    const depth = req.questions.find((q) => q.stage === 'depth' && !q.test)!.number
    expect(moved((w) => put(w, depth, 0))).toBeNull()
    // A story question after week 2.
    expect(moved((w) => put(w, numbersOf('story')[0], 2))).toBeNull()
    // The final mock before the last week; the technical mock before the last core week.
    expect(moved((w) => putMock(w, 'final', 0))).toBeNull()
    const lastCore = rulePlan(req).weeks.findLastIndex((w) =>
      w.questions.some((n) => numbersOf('core').includes(n)),
    )
    expect(lastCore).toBeGreaterThan(0)
    expect(moved((w) => putMock(w, 'technical', lastCore - 1))).toBeNull()
    expect(moved((w) => putMock(w, 'technical', lastCore))).not.toBeNull()
    // A behavioral mock before the last story or stories week.
    const lastStory = rulePlan(req).weeks.findLastIndex((w) =>
      w.questions.some((n) => [...numbersOf('story'), ...numbersOf('stories')].includes(n)),
    )
    if (lastStory > 0) expect(moved((w) => putMock(w, 'behavioral', lastStory - 1))).toBeNull()
    // A mock the request did not offer (already passed).
    const passed = { ...req, mocks: req.mocks.filter((k) => k !== 'final') }
    expect(checkPlan(rulePlan(req), passed)).toBeNull()
  })
})
