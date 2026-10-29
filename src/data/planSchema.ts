// The study plan's contract, shared by the browser (which builds the request and the rule-based
// plan) and the server (which asks DeepSeek and checks its reply). Plain functions only, so it
// runs in both. See docs/CURRENT_STATE.md.

import { checkLearner } from './learnerSchema.js'

export const WEEKLY_GOALS = [5, 10, 15, 20, 25, 30, 40, 50] as const
const MAX_WEEKS = 12

export type TestResult = 'right' | 'partly' | 'wrong'

// The path's stages a plan schedules (data/path.ts). The fifth, mock interviews, is `mocks`.
export const PLAN_STAGES = ['story', 'core', 'depth', 'stories'] as const
export type PlanStage = (typeof PLAN_STAGES)[number]
// The mock interview kinds, as data/behavioral's MOCKS (a test keeps them equal; that file pulls in
// the whole app, and this one must run on the server).
export const PLAN_MOCKS = ['behavioral', 'technical', 'final'] as const
export type PlanMock = (typeof PLAN_MOCKS)[number]

export type PlanRequest = {
  role: string
  // The student's local date, and their interview's, as YYYY-MM-DD.
  today: string
  interviewDate: string
  // The bank the interview is with, or '' when not given.
  bank: string
  weeklyGoal: number
  // How each topic went on the placement test, in the role's order (most important first).
  topics: { topic: string; right: number; partly: number; wrong: number; stopped: boolean }[]
  // What the plan may use: the path questions still to do, each in the stage it belongs to (story
  // and stories until Nailed It, core and depth until 8+), the mock interviews not yet passed, and
  // the study sessions that teach the student's weak concepts (`weak`: those concepts' titles).
  questions: {
    number: string
    topic: string
    stage: PlanStage
    difficulty: string
    test: TestResult | null
    score: number | null
  }[]
  mocks: PlanMock[]
  sessions: { id: string; title: string; topic: string; weak: string[] }[]
  // The student model (data/learner.ts), as context for the summary and the order.
  learner?: Record<string, unknown>
}

export type PlanWeek = { focus: string; sessions: string[]; questions: string[]; mocks: PlanMock[] }
export type PlanReply = { summary: string; weeks: PlanWeek[] }

const DATE = /^\d{4}-\d{2}-\d{2}$/
const dayNumber = (date: string) => {
  const [y, m, d] = date.split('-').map(Number)
  return Date.UTC(y, m - 1, d) / 86_400_000
}

// One week per 7 days left, at least 1 (interview this week) and at most 12.
export const weeksUntil = (today: string, interviewDate: string) =>
  Math.min(MAX_WEEKS, Math.max(1, Math.ceil((dayNumber(interviewDate) - dayNumber(today)) / 7)))

type Shape = Record<string, (v: unknown) => boolean>
const text = (max: number) => (v: unknown) =>
  typeof v === 'string' && v.trim() === v && v.length > 0 && v.length <= max
const count = (v: unknown) => Number.isInteger(v) && (v as number) >= 0 && (v as number) <= 100
const listOf = (max: number, item: (v: unknown) => boolean) => (v: unknown) =>
  Array.isArray(v) && v.length <= max && v.every(item)
// Exactly these keys, each passing its check.
const exact = (shape: Shape) => (v: unknown) =>
  !!v &&
  typeof v === 'object' &&
  !Array.isArray(v) &&
  Object.keys(v).length === Object.keys(shape).length &&
  Object.entries(shape).every(([k, ok]) => k in v && ok((v as Record<string, unknown>)[k]))

const mockKind = (v: unknown) => (PLAN_MOCKS as readonly unknown[]).includes(v)
const validDate = (v: unknown) =>
  typeof v === 'string' && DATE.test(v) && !Number.isNaN(dayNumber(v))

const requestShape = exact({
  role: text(60),
  today: validDate,
  interviewDate: validDate,
  bank: (v) => typeof v === 'string' && v.trim() === v && v.length <= 60,
  weeklyGoal: (v) => (WEEKLY_GOALS as readonly unknown[]).includes(v),
  topics: listOf(
    12,
    exact({
      topic: text(60),
      right: count,
      partly: count,
      wrong: count,
      stopped: (v) => typeof v === 'boolean',
    }),
  ),
  questions: listOf(
    600,
    exact({
      number: (v) => typeof v === 'string' && /^[A-Z]+-\d{1,4}$/.test(v),
      topic: text(60),
      stage: (v) => (PLAN_STAGES as readonly unknown[]).includes(v),
      difficulty: (v) => v === 'easy' || v === 'medium' || v === 'hard',
      test: (v) => v === null || v === 'right' || v === 'partly' || v === 'wrong',
      score: (v) => v === null || (count(v) && (v as number) <= 10),
    }),
  ),
  mocks: listOf(PLAN_MOCKS.length, mockKind),
  sessions: listOf(
    120,
    exact({
      id: (v) => typeof v === 'string' && /^[a-z0-9]+(-[a-z0-9]+)*-\d{1,3}$/.test(v),
      title: text(120),
      topic: text(60),
      weak: listOf(20, text(120)),
    }),
  ),
})

// The request, if it's well formed: the interview no earlier than today and within two years.
export function checkRequest(raw: unknown): PlanRequest | null {
  if (!raw || typeof raw !== 'object') return null
  const { learner, ...rest } = raw as Record<string, unknown>
  if (!requestShape(rest) || (learner !== undefined && !checkLearner(learner))) return null
  const r = raw as PlanRequest
  const days = dayNumber(r.interviewDate) - dayNumber(r.today)
  return days >= 0 && days <= 730 ? r : null
}

// The most sessions in a week, and what each week keeps of the goal for questions (mocks count
// for neither).
const WEEK_SESSIONS = 2
export const weekQuestions = (weeklyGoal: number) => weeklyGoal - WEEK_SESSIONS

// A plan for this request, if it keeps every rule: one week per 7 days left; IDs and mocks only
// from the request, none twice; each week within its 2 sessions and the goal's questions; something
// to do. The path's order: every Your Story question in week 1 or 2; no often-asked (depth)
// question in a week before a core or missed one; the behavioral mock no earlier than the last
// week with a story, the technical mock none earlier than the last with a core question, and the
// final round only in the last week.
export function checkPlan(raw: unknown, req: PlanRequest): PlanReply | null {
  const weekShape = exact({
    focus: text(80),
    sessions: listOf(WEEK_SESSIONS, (v) => typeof v === 'string'),
    questions: listOf(weekQuestions(req.weeklyGoal), (v) => typeof v === 'string'),
    mocks: listOf(PLAN_MOCKS.length, mockKind),
  })
  if (!exact({ summary: text(400), weeks: listOf(MAX_WEEKS, weekShape) })(raw)) return null
  const plan = raw as PlanReply
  const last = plan.weeks.length - 1
  if (plan.weeks.length !== weeksUntil(req.today, req.interviewDate)) return null
  const asked = new Map(req.questions.map((q) => [q.number, q]))
  const numbers = new Set(asked.keys())
  const sessions = new Set(req.sessions.map((s) => s.id))
  const mocks = new Set<string>(req.mocks)
  const seen = new Set<string>()
  // The last week holding a question that `is` true for, or -1.
  const lastWeek = (is: (q: PlanRequest['questions'][number]) => boolean) =>
    plan.weeks.reduce((at, w, i) => (w.questions.some((n) => is(asked.get(n)!)) ? i : at), -1)
  for (const w of plan.weeks)
    for (const [ids, allowed] of [
      [w.sessions, sessions],
      [w.questions, numbers],
      [w.mocks, mocks],
    ] as const)
      for (const id of ids) {
        if (!allowed.has(id) || seen.has(id)) return null
        seen.add(id)
      }
  const missed = (q: PlanRequest['questions'][number]) => q.test === 'wrong' || q.test === 'partly'
  const lastFirst = lastWeek((q) => q.stage === 'core' || missed(q))
  const lastBehavioral = lastWeek((q) => q.stage === 'story' || q.stage === 'stories')
  const lastCore = lastWeek((q) => q.stage === 'core')
  for (const [i, w] of plan.weeks.entries()) {
    for (const n of w.questions) {
      const q = asked.get(n)!
      if (q.stage === 'story' && i > 1) return null
      if (q.stage === 'depth' && !missed(q) && i < lastFirst) return null
    }
    for (const k of w.mocks)
      if (
        (k === 'behavioral' && i < lastBehavioral) ||
        (k === 'technical' && i < lastCore) ||
        (k === 'final' && i < last)
      )
        return null
  }
  return seen.size ? plan : null
}
