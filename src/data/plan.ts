import { ownerFetch } from '@/lib/ownerFetch'
import { useSyncExternalStore } from 'react'
import { dayKey, startOfDay } from './activity'
import { CHAPTER_SHORT, type Chapter, type Role } from './curriculum'
import { focusAreas } from './focus'
import { testItems, testTopics } from './placement'
import { checkPlan, WEEKLY_GOALS, weeksUntil, type PlanReply, type PlanRequest } from './planSchema'
import { lastScore, progressWriteGuard, savePlan, type Progress, type StudyPlan } from './progress'
import { chapterOf, questionByNumber } from './questionIndex'
import { tierOf, yourListFlat } from './relevance'
import { findLesson } from './sessions'
import { daysUntil, setGoals, type Goals } from '@/lib/goals'

// The study plan (docs/placement-and-plan.md): the weeks from today to the interview, built from
// the placement test and everything practiced so far. DeepSeek plans it when the server has a
// key (server/plan.ts); otherwise, or if its reply fails a check, the rules below do, and the plan
// says so.

// What the planner gets: the test by topic, the role's list questions not already at 8+, and the
// study sessions for the student's weak concepts, most-missed first.
export function planRequest(
  role: Role,
  goals: { interviewDate: string; bank: string; weeklyGoal: number },
  progress: Progress,
  today = dayKey(Date.now()),
): PlanRequest {
  const test = progress.placement?.role === role ? progress.placement : undefined
  const items = test ? testItems(test, progress.drills) : []
  const results = new Map(items.map((i) => [i.question.id, i.result]))
  const sessions = new Map<string, PlanRequest['sessions'][number]>()
  for (const { concept } of focusAreas(progress.drills, {}, progress.sessions).concepts) {
    const lesson = concept.lessons[0]
    const found = lesson && findLesson(lesson)
    if (!found) continue
    const s = sessions.get(lesson) ?? {
      id: lesson,
      title: found.lesson.title,
      topic: found.chapter,
      weak: [],
    }
    s.weak.push(concept.title)
    sessions.set(lesson, s)
  }
  return {
    role,
    today,
    interviewDate: goals.interviewDate,
    bank: goals.bank,
    weeklyGoal: goals.weeklyGoal,
    topics: testTopics(items),
    // The always- and usually-asked questions only, whatever the depth: a plan's weeks are short.
    questions: yourListFlat(role, 'focused')
      .filter((x) => (lastScore(progress.drills[x.id]) ?? 0) < 8)
      .map((x) => ({
        number: x.number,
        topic: chapterOf(x),
        tier: tierOf(role, 'focused', x) === 'always' ? 'always' : 'usually',
        difficulty: x.difficulty,
        test: results.get(x.id) ?? null,
        score: lastScore(progress.drills[x.id]) ?? null,
      })),
    sessions: [...sessions.values()],
  }
}

// "Fri, Nov 13", from a YYYY-MM-DD date or a timestamp.
export const formatDay = (date: string | number) =>
  new Date(typeof date === 'number' ? date : `${date}T00:00`).toLocaleDateString('en-US', {
    weekday: 'short',
    month: 'short',
    day: 'numeric',
  })

// The rule-based plan: up to two study sessions at the start of each week while they last, then
// questions: the test's wrong and partly right ones, the untested always-asked ones (weakest topic
// on the test first), practiced always-asked ones under 8, then untested usually-asked ones.
export function rulePlan(req: PlanRequest): PlanReply {
  const n = weeksUntil(req.today, req.interviewDate)
  const rightShare = (topic: string) => {
    const t = req.topics.find((t) => t.topic === topic)
    const asked = t ? t.right + t.partly + t.wrong : 0
    return asked ? t!.right / asked : 0.5
  }
  const q = req.questions
  const byTopic = (list: typeof q) =>
    [...list].sort((a, b) => rightShare(a.topic) - rightShare(b.topic))
  const queue = [
    ...q.filter((x) => x.test === 'wrong'),
    ...q.filter((x) => x.test === 'partly'),
    ...byTopic(q.filter((x) => x.tier === 'always' && !x.test && x.score === null)),
    ...byTopic(q.filter((x) => x.tier === 'always' && !x.test && x.score !== null)),
    ...byTopic(q.filter((x) => x.tier === 'usually' && !x.test)),
  ]
  const sessions = [...req.sessions]
  const perWeek = Math.max(2, Math.ceil(sessions.length / n))
  const weeks = Array.from({ length: n }, (_, i) => {
    const s = sessions.splice(0, Math.min(perWeek, req.weeklyGoal))
    const qs = queue.splice(0, req.weeklyGoal - s.length)
    const counts = new Map<string, number>()
    for (const t of [...s.map((x) => x.topic), ...qs.map((x) => x.topic)])
      counts.set(t, (counts.get(t) ?? 0) + 1)
    const topics = [...counts]
      .sort((a, b) => b[1] - a[1])
      .slice(0, 2)
      .map(([t]) => CHAPTER_SHORT[t as Chapter] ?? t)
    const focus = i === n - 1 && n > 1 ? [...topics, 'then a mock interview'] : topics
    return {
      focus: (focus.join(', ') || 'Keep your scores fresh').slice(0, 80).trim(),
      sessions: s.map((x) => x.id),
      questions: qs.map((x) => x.number),
    }
  })
  const planned = weeks.reduce((sum, w) => sum + w.questions.length, 0)
  const studied = req.sessions.length
    ? `${req.sessions.length} study ${req.sessions.length === 1 ? 'session' : 'sessions'} for your weak spots and `
    : ''
  const missedFirst = q.some((x) => x.test && x.test !== 'right')
    ? ', the ones you missed first'
    : ''
  return {
    summary: `${n} ${n === 1 ? 'week' : 'weeks'} to ${formatDay(req.interviewDate)} at ${req.weeklyGoal} a week: ${studied}${planned} questions${missedFirst}.`,
    weeks,
  }
}

// Whether the plan fits everything that matters, worked out here rather than taken from the AI: the
// always-asked and missed questions it leaves out, and the weekly goal that would fit them.
function coverage(req: PlanRequest, plan: PlanReply) {
  const planned = new Set(plan.weeks.flatMap((w) => w.questions))
  const needed = req.questions.filter((x) => x.tier === 'always' || x.test)
  const left = needed.filter((x) => !planned.has(x.number)).length
  if (!left) return ''
  const n = plan.weeks.length
  const enough = WEEKLY_GOALS.find((g) => n * g >= needed.length + req.sessions.length)
  return enough
    ? ` ${left} always-asked or missed ${left === 1 ? 'question doesn’t' : 'questions don’t'} fit; ${enough} a week would fit them.`
    : ` ${left} always-asked or missed ${left === 1 ? 'question doesn’t' : 'questions don’t'} fit, more than 50 a week can cover.`
}

// Builds a plan and saves it. DeepSeek's is used only if it passes the same checks the server
// ran and every ID is one this app has.
let building = false
let generation = 0
let pending: AbortController | null = null
const listeners = new Set<() => void>()
const setBuilding = (b: boolean) => {
  building = b
  listeners.forEach((l) => l())
}
export const usePlanBuilding = () =>
  useSyncExternalStore(
    (l) => {
      listeners.add(l)
      return () => listeners.delete(l)
    },
    () => building,
  )

export async function buildPlan(req: PlanRequest) {
  const valid = progressWriteGuard()
  const request = ++generation
  pending?.abort()
  const abort = new AbortController()
  pending = abort
  const timer = setTimeout(() => abort.abort(), 80_000)
  setBuilding(true)
  try {
    let reply: PlanReply | null = null
    try {
      const res = await ownerFetch('/api/plan', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(req),
        signal: abort.signal,
      })
      reply = res.ok ? checkPlan(await res.json(), req) : null
    } catch {
      // No server, no key, offline or too slow: plan by rules.
    }
    const real = !!reply?.weeks.every(
      (w) =>
        w.questions.every((n) => questionByNumber(n)) && w.sessions.every((s) => findLesson(s)),
    )
    const made = real ? reply! : rulePlan(req)
    const plan: StudyPlan = {
      ...made,
      summary: made.summary + coverage(req, made),
      role: req.role,
      interviewDate: req.interviewDate,
      weeklyGoal: req.weeklyGoal,
      start: req.today,
      createdAt: Date.now(),
      by: real ? 'ai' : 'rules',
    }
    if (request === generation && valid()) savePlan(plan)
    return plan
  } finally {
    clearTimeout(timer)
    if (request === generation) {
      pending = null
      setBuilding(false)
    }
  }
}

// Saves the student's goals; a new role (`roleChanged`), bank, date or weekly goal rebuilds the
// plan from that role's test.
// Progress's This week and the welcome screen's setup both save through here.
export function saveGoals(
  goals: Goals,
  next: Goals,
  role: Role,
  progress: Progress,
  roleChanged = false,
) {
  setGoals(next)
  if (
    roleChanged ||
    next.interviewDate !== goals.interviewDate ||
    next.bank !== goals.bank ||
    next.weeklyGoal !== goals.weeklyGoal
  )
    replan(role, next, progress)
}

// Rebuilds the plan from the role's finished test, when there's an interview date still ahead.
export function replan(role: Role, goals: Goals, progress: Progress) {
  generation++
  pending?.abort()
  pending = null
  if (building) setBuilding(false)
  const test = progress.placement
  if (!goals.interviewDate || daysUntil(goals.interviewDate) < 0) return
  if (test?.role !== role || !test.finishedAt) return
  void buildPlan(planRequest(role, { ...goals, interviewDate: goals.interviewDate }, progress))
}

export type PlanItem = { kind: 'session' | 'question'; id: string; done: boolean }

// The plan's current week (0-based), counted in 7-day steps from the day it was made.
export const planWeek = (plan: StudyPlan, now = Date.now()) => {
  const [y, m, d] = plan.start.split('-').map(Number)
  const days = Math.round((startOfDay(now) - new Date(y, m - 1, d).getTime()) / 86_400_000)
  return Math.min(plan.weeks.length - 1, Math.max(0, Math.floor(days / 7)))
}

// A week's items, done once practiced since the plan was made: a question drilled, a session
// with a concept understood in its quick checks.
export function weekItems(plan: StudyPlan, week: number, progress: Progress): PlanItem[] {
  const w = plan.weeks[week]
  const since = (at: number) => at >= plan.createdAt
  return [
    ...w.sessions.map((id) => ({
      kind: 'session' as const,
      id,
      done: Object.values(progress.sessions[id] ?? {}).some(
        (c) => c.status === 'understood' && since(c.at),
      ),
    })),
    ...w.questions.map((n) => ({
      kind: 'question' as const,
      id: n,
      done: !!progress.drills[questionByNumber(n)?.id ?? '']?.attempts?.some((a) => since(a.at)),
    })),
  ]
}

// Whether the plan still applies: same role and interview date, and the date hasn't passed.
export const planApplies = (
  plan: StudyPlan | undefined,
  role: Role,
  interviewDate: string | null,
) =>
  !!plan &&
  plan.role === role &&
  plan.interviewDate === interviewDate &&
  interviewDate >= dayKey(Date.now())

// The next thing to do on the plan: the first item not done, this week or after.
export function nextPlanItem(plan: StudyPlan, progress: Progress, now = Date.now()) {
  for (let w = planWeek(plan, now); w < plan.weeks.length; w++) {
    const item = weekItems(plan, w, progress).find((i) => !i.done)
    if (item) return { ...item, week: w }
  }
  return null
}
