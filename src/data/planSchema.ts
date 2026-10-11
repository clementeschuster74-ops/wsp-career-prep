// The study plan's contract, shared by the browser (which builds the request and the rule-based
// plan) and the server (which asks DeepSeek and checks its reply). Plain functions only, so it
// runs in both. See docs/placement-and-plan.md.

export const WEEKLY_GOALS = [10, 20, 30, 50] as const
const MAX_WEEKS = 12

export type TestResult = 'right' | 'partly' | 'wrong'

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
  // What the plan may use: the role's list questions not already at 8+, and the study sessions
  // that teach the student's weak concepts (`weak`: those concepts' titles).
  questions: {
    number: string
    topic: string
    tier: 'always' | 'frequently'
    difficulty: string
    test: TestResult | null
    score: number | null
  }[]
  sessions: { id: string; title: string; topic: string; weak: string[] }[]
}

export type PlanWeek = { focus: string; sessions: string[]; questions: string[] }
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
      tier: (v) => v === 'always' || v === 'frequently',
      difficulty: (v) => v === 'easy' || v === 'medium' || v === 'hard',
      test: (v) => v === null || v === 'right' || v === 'partly' || v === 'wrong',
      score: (v) => v === null || (count(v) && (v as number) <= 10),
    }),
  ),
  sessions: listOf(
    120,
    exact({
      id: (v) => typeof v === 'string' && /^[a-z]+(-[a-z]+)*-\d{1,3}$/.test(v),
      title: text(120),
      topic: text(60),
      weak: listOf(20, text(120)),
    }),
  ),
})

// The request, if it's well formed: the interview no earlier than today and within two years.
export function checkRequest(raw: unknown): PlanRequest | null {
  if (!requestShape(raw)) return null
  const r = raw as PlanRequest
  const days = dayNumber(r.interviewDate) - dayNumber(r.today)
  return days >= 0 && days <= 730 ? r : null
}

// A plan for this request, if it keeps every rule: one week per 7 days left; IDs only from the
// request's questions and sessions, none twice; each week within the weekly goal; no
// frequently-asked question in a week before an always-asked or missed one; something to do.
export function checkPlan(raw: unknown, req: PlanRequest): PlanReply | null {
  const weekShape = exact({
    focus: text(80),
    sessions: listOf(req.weeklyGoal, (v) => typeof v === 'string'),
    questions: listOf(req.weeklyGoal, (v) => typeof v === 'string'),
  })
  if (!exact({ summary: text(400), weeks: listOf(MAX_WEEKS, weekShape) })(raw)) return null
  const plan = raw as PlanReply
  if (plan.weeks.length !== weeksUntil(req.today, req.interviewDate)) return null
  const questions = new Set(req.questions.map((q) => q.number))
  const sessions = new Set(req.sessions.map((s) => s.id))
  const seen = new Set<string>()
  for (const w of plan.weeks) {
    if (w.sessions.length + w.questions.length > req.weeklyGoal) return null
    for (const [ids, allowed] of [
      [w.sessions, sessions],
      [w.questions, questions],
    ] as const)
      for (const id of ids) {
        if (!allowed.has(id) || seen.has(id)) return null
        seen.add(id)
      }
  }
  const first = new Set(
    req.questions.filter((q) => q.tier === 'always' || q.test).map((q) => q.number),
  )
  const weekOf = (want: boolean) =>
    plan.weeks.map((w, i) => (w.questions.some((n) => first.has(n) === want) ? i : -1))
  const lastFirst = Math.max(...weekOf(true))
  const firstLater = Math.min(...weekOf(false).filter((i) => i >= 0))
  return seen.size && firstLater >= lastFirst ? plan : null
}
