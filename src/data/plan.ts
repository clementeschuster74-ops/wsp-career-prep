import { ownerFetch } from '@/lib/ownerFetch'
import { withLearner } from '@/lib/withLearner'
import { useSyncExternalStore } from 'react'
import { dayKey, mockFinished, startOfDay } from './activity'
import { MOCKS, mockKindOf, mockProgress, MOCK_NAME, setQuestions } from './behavioral'
import {
  CHAPTER_SHORT,
  CURRICULA,
  technicalChaptersFor,
  type Chapter,
  type Role,
} from './curriculum'
import { focusAreas } from './focus'
import { testItems, testTopics } from './placement'
import {
  checkPlan,
  weekQuestions,
  WEEKLY_GOALS,
  weeksUntil,
  type PlanMock,
  type PlanReply,
  type PlanRequest,
  type PlanStage,
} from './planSchema'
import { lastScore, progressWriteGuard, savePlan, type Progress, type StudyPlan } from './progress'
import { chapterOf, questionByNumber, wordingOf, type QuestionEntry } from './questionIndex'
import { bandOf } from './questionMeta'
import { yourList } from './relevance'
import { findLesson } from './sessions'
import { daysUntil, setGoals, type Goals } from '@/lib/goals'
import { PAGE_PATH } from '@/lib/routes'

// The study plan (docs/CURRENT_STATE.md): the weeks from today to the interview, built from
// the placement test and everything practiced so far. DeepSeek plans it when the server has a
// key (server/plan.ts); otherwise, or if its reply fails a check, the rules below do, and the plan
// says so.

// The questions on the role's path, each in the stage it belongs to: Your Story and Behavioral
// Stories (their sets, which hold the signature piece), then the technical list's always-asked
// (core) and often-asked (depth) questions. A question is on the path once, in the first stage
// that names it: a signature piece can also be a technical question.
function pathQuestions(role: Role) {
  const technical = technicalChaptersFor(role)
  const list = yourList(role).filter((t) => technical.includes(t.topic))
  const staged: [QuestionEntry[], PlanStage][] = [
    [setQuestions(role, 'story').flatMap((n) => questionByNumber(n) ?? []), 'story'],
    [setQuestions(role, 'stories').flatMap((n) => questionByNumber(n) ?? []), 'stories'],
    [list.flatMap((t) => t.always), 'core'],
    [list.flatMap((t) => t.usually), 'depth'],
  ]
  const path = new Map<string, { x: QuestionEntry; stage: PlanStage }>()
  for (const [xs, stage] of staged)
    for (const x of xs) if (!path.has(x.id)) path.set(x.id, { x, stage })
  return [...path.values()]
}

// The study sessions that teach the student's weak concepts, most-missed first.
function weakSessions(progress: Progress): PlanRequest['sessions'] {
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
  return [...sessions.values()]
}

// What the planner gets: the test by topic, the path questions still to do (a story or stories
// question until Nailed It, a core or depth one until 8+), the mock interviews not yet passed, and
// the study sessions for the student's weak concepts, most-missed first.
export function planRequest(
  role: Role,
  goals: { interviewDate: string; bank: string; weeklyGoal: number },
  progress: Progress,
  today = dayKey(Date.now()),
): PlanRequest {
  const test = progress.placement?.role === role ? progress.placement : undefined
  const items = test ? testItems(test, progress.drills) : []
  const results = new Map(items.map((i) => [i.question.id, i.result]))
  const todo = (x: QuestionEntry, stage: PlanStage) => {
    const score = lastScore(progress.drills[x.id])
    return stage === 'story' || stage === 'stories' ? bandOf(score) !== 'nailed' : (score ?? 0) < 8
  }
  return {
    role,
    today,
    interviewDate: goals.interviewDate,
    bank: goals.bank,
    weeklyGoal: goals.weeklyGoal,
    topics: testTopics(items),
    questions: pathQuestions(role)
      .filter(({ x, stage }) => todo(x, stage))
      .map(({ x, stage }) => ({
        number: x.number,
        topic: chapterOf(x),
        stage,
        difficulty: x.difficulty,
        test: results.get(x.id) ?? null,
        score: lastScore(progress.drills[x.id]) ?? null,
      })),
    mocks: MOCKS.filter((k) => !mockProgress(role, progress, k).passed),
    sessions: weakSessions(progress),
  }
}

// "Fri, Nov 13", from a YYYY-MM-DD date or a timestamp.
export const formatDay = (date: string | number) =>
  new Date(typeof date === 'number' ? date : `${date}T00:00`).toLocaleDateString('en-US', {
    weekday: 'short',
    month: 'short',
    day: 'numeric',
  })

// The rule-based plan, in the path's order: Your Story first (weeks 1 and 2), then the test's wrong
// and partly right questions, the untested always-asked ones (weakest topic on the test first),
// practiced always-asked ones under 8, the Behavioral Stories, and last the often-asked ones. Each
// week starts with up to two study sessions. A mock comes the week after the questions it follows
// (the final round in the last week).
export function rulePlan(req: PlanRequest): PlanReply {
  const n = weeksUntil(req.today, req.interviewDate)
  const cap = weekQuestions(req.weeklyGoal)
  const rightShare = (topic: string) => {
    const t = req.topics.find((t) => t.topic === topic)
    const asked = t ? t.right + t.partly + t.wrong : 0
    return asked ? t!.right / asked : 0.5
  }
  const q = req.questions
  const byTopic = (list: typeof q) =>
    [...list].sort((a, b) => rightShare(a.topic) - rightShare(b.topic))
  const stage = (s: PlanStage) => q.filter((x) => x.stage === s)
  const missed = (r: 'wrong' | 'partly') => q.filter((x) => x.stage !== 'story' && x.test === r)
  const queue = [
    // Only what fits in weeks 1 and 2: Your Story later would break the plan's order.
    ...stage('story').slice(0, Math.min(n, 2) * cap),
    ...missed('wrong'),
    ...missed('partly'),
    ...byTopic(stage('core').filter((x) => x.score === null)),
    ...byTopic(stage('core').filter((x) => x.score !== null)),
    ...stage('stories'),
    ...byTopic(stage('depth')),
  ]
  const todo = [...new Set(queue)]
  const sessions = [...req.sessions]
  const perWeek = Math.min(2, Math.ceil(sessions.length / n))
  const weeks = Array.from({ length: n }, () => ({
    s: sessions.splice(0, perWeek),
    qs: todo.splice(0, cap),
  }))
  const lastWith = (is: (x: (typeof q)[number]) => boolean) =>
    weeks.reduce((at, w, i) => (w.qs.some(is) ? i : at), -1)
  const mockWeek: Record<PlanMock, number> = {
    behavioral: Math.min(lastWith((x) => x.stage === 'story' || x.stage === 'stories') + 1, n - 1),
    technical: Math.min(lastWith((x) => x.stage === 'core') + 1, n - 1),
    final: n - 1,
  }
  const result = weeks.map(({ s, qs }, i) => {
    const mocks = req.mocks.filter((k) => mockWeek[k] === i)
    const counts = new Map<string, number>()
    for (const t of [...s.map((x) => x.topic), ...qs.map((x) => x.topic)])
      counts.set(t, (counts.get(t) ?? 0) + 1)
    const topics = [...counts]
      .sort((a, b) => b[1] - a[1])
      .slice(0, 2)
      .map(([t]) => CHAPTER_SHORT[t as Chapter] ?? t)
    const focus = mocks.length ? [...topics, 'then a mock interview'] : topics
    return {
      focus: (focus.join(', ') || 'Keep your scores fresh').slice(0, 80).trim(),
      sessions: s.map((x) => x.id),
      questions: qs.map((x) => x.number),
      mocks,
    }
  })
  const planned = result.reduce((sum, w) => sum + w.questions.length, 0)
  const studied = req.sessions.length
    ? `${req.sessions.length} study ${req.sessions.length === 1 ? 'session' : 'sessions'} for your weak spots and `
    : ''
  const missedFirst = q.some((x) => x.test && x.test !== 'right')
    ? ', the ones you missed first'
    : ''
  const mocked = req.mocks.length
    ? ` plus ${req.mocks.length} mock ${req.mocks.length === 1 ? 'interview' : 'interviews'}`
    : ''
  return {
    summary: `${n} ${n === 1 ? 'week' : 'weeks'} to ${formatDay(req.interviewDate)} at ${req.weeklyGoal} a week: ${studied}${planned} questions${missedFirst}${mocked}.`,
    weeks: result,
  }
}

// Whether the plan fits everything that matters, worked out here rather than taken from the AI: the
// questions before Depth (Your Story, Core Technicals, Behavioral Stories) and the missed ones it
// leaves out, and the weekly goal that would fit them.
function coverage(req: PlanRequest, plan: PlanReply) {
  const planned = new Set(plan.weeks.flatMap((w) => w.questions))
  const needed = req.questions.filter((x) => x.stage !== 'depth' || x.test)
  const left = needed.filter((x) => !planned.has(x.number)).length
  if (!left) return ''
  const n = plan.weeks.length
  const enough = WEEKLY_GOALS.find((g) => n * weekQuestions(g) >= needed.length)
  const what = `${left} essential ${left === 1 ? 'question doesn’t' : 'questions don’t'} fit`
  return enough
    ? ` ${what}; ${enough} a week would fit them.`
    : ` ${what}, more than 50 a week can cover.`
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
        body: JSON.stringify(await withLearner(req)),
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

export type PlanItem = { kind: 'session' | 'question' | 'mock'; id: string; done: boolean }

// The plan's current week (0-based), counted in 7-day steps from the day it was made.
export const planWeek = (plan: StudyPlan, now = Date.now()) => {
  const [y, m, d] = plan.start.split('-').map(Number)
  const days = Math.round((startOfDay(now) - new Date(y, m - 1, d).getTime()) / 86_400_000)
  return Math.min(plan.weeks.length - 1, Math.max(0, Math.floor(days / 7)))
}

// A week's items, done once practiced since the plan was made: a question drilled, a session
// with a concept understood in its quick checks, a mock interview of its kind finished (id: the kind).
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
    ...w.mocks.map((k) => ({
      kind: 'mock' as const,
      id: k,
      done: Object.values(progress.mocks).some(
        (m) => mockFinished(m) && mockKindOf(m) === k && since(m.updatedAt),
      ),
    })),
  ]
}

// Before there's a plan, what to take this week, `rows` in all: the study sessions for the weak
// concepts, most-missed first, then the next session not yet understood in each of the role's
// topics (the ones that matter most first), and last the first mock interview not yet passed.
export function unplannedWeek(role: Role, progress: Progress, rows: number): PlanItem[] {
  const mock = MOCKS.find((k) => !mockProgress(role, progress, k).passed)
  const understood = (id: string) =>
    Object.values(progress.sessions[id] ?? {}).some((c) => c.status === 'understood')
  const next = technicalChaptersFor(role).flatMap(
    (chapter) =>
      CURRICULA[chapter].flatMap((s) => s.lessons).find((l) => !understood(l.id))?.id ?? [],
  )
  const sessions = [...new Set([...weakSessions(progress).map((s) => s.id), ...next])]
  return [
    ...sessions
      .slice(0, mock ? rows - 1 : rows)
      .map((id) => ({ kind: 'session' as const, id, done: false })),
    ...(mock ? [{ kind: 'mock' as const, id: mock, done: false }] : []),
  ]
}

// A plan item's name: the question, "Study: lesson", or the mock ("A technical mock").
export function itemTitle(item: PlanItem) {
  if (item.kind === 'mock') return MOCK_NAME[item.id as PlanMock]
  if (item.kind === 'question') return wordingOf(questionByNumber(item.id)) ?? item.id
  return `Study: ${findLesson(item.id)?.lesson.title ?? item.id}`
}

// Where a plan item opens: the question's drill, the session, or Mock interviews.
export const itemPath = (item: PlanItem) =>
  item.kind === 'mock'
    ? PAGE_PATH['mock-interviews']
    : item.kind === 'session'
      ? `${PAGE_PATH.coaching}/${item.id}`
      : `${PAGE_PATH['question-bank']}/${item.id}?drill=1`

// Whether the plan lists a question that's no longer on the role's path (its rating changed, or
// the question was merged). Worked out from who's on the path, not from scores: a question drilled
// to Nailed It is progress, not a reason to rebuild.
export const planStale = (plan: StudyPlan, role: Role) => {
  const path = new Set(pathQuestions(role).map(({ x }) => x.number))
  return plan.weeks.some((w) => w.questions.some((n) => !path.has(n)))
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
