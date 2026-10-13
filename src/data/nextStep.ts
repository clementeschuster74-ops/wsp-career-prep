import { ownerFetch } from '@/lib/ownerFetch'
import { useEffect, useState } from 'react'
import { dayKey, practiceStats, practiceThisWeek } from './activity'
import type { Role } from './curriculum'
import { testItems, TEST_SIZE } from './placement'
import { nextPlanItem, planApplies } from './plan'
import {
  conversationsFor,
  lastScore,
  mockTitle,
  mocksByDate,
  ownQuestion,
  setsByDate,
  type DrillRecord,
  type Progress,
} from './progress'
import {
  chapterOf,
  questionById,
  questionByNumber,
  type QuestionInfo as Question,
} from './questionIndex'
import type { reportCard, TopicGrade } from './readiness'
import { findLesson } from './sessions'
import { sessionStatus } from './sessionStatus'
import { daysUntil, type Goals } from '@/lib/goals'
import { PAGE_PATH, questionsUrl, setsUrl, TEST_PATH, type QuestionView } from '@/lib/routes'

// Progress's recommended next step. Every step the student can take from here right now, best
// first by the rules below; the first is the rule-based pick. When the server has a key, DeepSeek
// picks one of them from the facts of their practice (server/nextStep.ts), and says why.

export const ALL: QuestionView = {
  topic: null,
  q: '',
  yours: false,
  tiers: [],
  difficulties: [],
  scores: [],
  tags: [],
  starred: false,
  concept: null,
  page: 1,
}

export type Action = { label: string; to: string; reason?: string }
export type Step = { id: string; title: string; detail: string; action: Action }
type Card = ReturnType<typeof reportCard>

// The rules' order: unfinished work first (the latest mock interview or study session, then the
// placement test), then the study plan's next item, or the placement test once there's an
// interview date to plan for; then each topic's step toward the goal, then a mock interview (first
// once every topic is at the goal); then the other things worth doing: the study sessions for weak
// spots, the questions marked Weak, and the newest study sets.
export function nextSteps(
  card: Card,
  progress: Progress,
  role: Role,
  goals: Goals,
  weak: Record<string, string[]> = {},
): Step[] {
  const steps: Step[] = []
  const mock = mocksByDate(progress).find((m) => !m.done)
  const study = Object.values(progress.conversations)
    .sort((a, b) => b.updatedAt - a.updatedAt)
    .map((c) => ({ c, found: findLesson(c.lessonId) }))
    .find(({ found }) => found && sessionStatus(found.lesson, progress) === 'in-progress')
  const mockStep: Step[] = mock
    ? [
        {
          id: `mock:${mock.id}`,
          title: `Finish your mock interview: ${mockTitle(mock)}`,
          detail: 'Pick up at the question you were on.',
          action: { label: 'Resume', to: `${PAGE_PATH['mock-interviews']}/${mock.id}` },
        },
      ]
    : []
  const lesson = study?.found?.lesson
  const studyStep: Step[] = lesson
    ? [
        {
          id: `study:${lesson.id}`,
          title: `Finish your study session: ${lesson.title}`,
          detail: 'Continue the conversation where you left it.',
          action: {
            label: 'Continue',
            to: `${PAGE_PATH.coaching}/${lesson.id}?c=${encodeURIComponent(conversationsFor(progress, lesson.id)[0]?.id ?? study!.c.id)}`,
          },
        },
      ]
    : []
  const mockFirst = mock && (!study || mock.updatedAt >= study.c.updatedAt)
  steps.push(...(mockFirst ? [...mockStep, ...studyStep] : [...studyStep, ...mockStep]))

  const test = progress.placement?.role === role ? progress.placement : undefined
  if (test && !test.finishedAt) {
    const items = testItems(test, progress.drills)
    const answered = items.filter((i) => i.result).length
    const asked = items.filter((i) => !i.dropped).length
    steps.push(
      answered
        ? {
            id: 'placement',
            title: 'Finish your placement test',
            detail: `${answered} of ${asked} answered. Pick up where you stopped.`,
            action: { label: 'Resume', to: TEST_PATH },
          }
        : {
            id: 'placement',
            title: 'Take the placement test',
            detail: `${asked} questions from your ${role} list, about an hour.`,
            action: { label: 'Start', to: TEST_PATH },
          },
    )
  }
  const plan = planApplies(progress.plan, role, goals.interviewDate) ? progress.plan! : null
  const item = plan && nextPlanItem(plan, progress)
  if (plan && item) {
    const detail = `From your plan, week ${item.week + 1} of ${plan.weeks.length}.`
    const x = item.kind === 'question' ? questionByNumber(item.id) : null
    const lesson = item.kind === 'session' ? findLesson(item.id)?.lesson : undefined
    if (x)
      steps.push({
        id: `plan:${x.number}`,
        title: x.q,
        detail: `${x.number} · ${detail}`,
        action: { label: 'Start drill', to: `${PAGE_PATH['question-bank']}/${x.number}?drill=1` },
      })
    else if (lesson)
      steps.push({
        id: `plan:${lesson.id}`,
        title: `Study: ${lesson.title}`,
        detail,
        action: { label: 'Study it', to: `${PAGE_PATH.coaching}/${lesson.id}` },
      })
  }
  const days = goals.interviewDate ? daysUntil(goals.interviewDate) : -1
  if (!test && days >= 0)
    steps.push({
      id: 'placement',
      title: 'Take the placement test',
      detail: `${TEST_SIZE} questions from your ${role} list, about an hour. Your plan for the ${days === 1 ? 'day' : `${days} days`} to your interview is built from it.`,
      action: { label: 'Start', to: TEST_PATH },
    })

  for (const t of card.topics) {
    const action = topicAction(t, progress.drills, true)
    if (action)
      steps.push({
        id: `topic:${t.topic}`,
        title: `Practice ${t.topic}`,
        detail: action.reason ?? action.label,
        action: { ...action, label: 'Start drill' },
      })
  }
  const atGoal = !steps.some((s) => s.id.startsWith('topic:'))
  steps.push({
    id: 'mock:new',
    title: 'Run a mock interview',
    detail: atGoal
      ? 'Every topic on your list is at the goal. Test it under interview conditions.'
      : 'Answer questions under interview conditions, with a scored report at the end.',
    action: { label: 'Start', to: `${PAGE_PATH['mock-interviews']}/new` },
  })

  for (const [lessonId, concepts] of Object.entries(weak)) {
    const lesson = findLesson(lessonId)?.lesson
    if (lesson && !steps.some((s) => s.id.endsWith(`:${lessonId}`)))
      steps.push({
        id: `weak:${lessonId}`,
        title: `Study: ${lesson.title}`,
        detail: `Missed on more than one question: ${concepts.join(', ')}.`,
        action: { label: 'Study it', to: `${PAGE_PATH.coaching}/${lessonId}` },
      })
  }
  const marked = Object.keys(progress.tags)
    .filter((id) => progress.tags[id] === 'weak')
    .map(questionOf)
    .filter((x): x is Question => !!x)
    .sort((a, b) => a.number.localeCompare(b.number, undefined, { numeric: true }))
  if (marked.length)
    steps.push({
      id: 'tagged:weak',
      title: `Redo the ${marked.length === 1 ? 'question' : `${marked.length} questions`} you marked Weak`,
      detail: marked
        .slice(0, 3)
        .map((x) => x.number)
        .join(', ')
        .concat(marked.length > 3 ? '…' : ''),
      action: {
        label: 'Start drill',
        to: questionsUrl({ ...ALL, tags: ['weak'] }, marked[0].number, true),
      },
    })
  for (const set of setsByDate(progress)
    .filter((s) => s.items.length)
    .slice(0, 3))
    steps.push({
      id: `set:${set.id}`,
      title: `Work through your set: ${set.name}`,
      detail: `${set.items.length} ${set.items.length === 1 ? 'question' : 'questions'}, in your order.`,
      action: { label: 'Open set', to: setsUrl(set.id) },
    })
  return steps
}

const questionOf = (id: string) => questionById(id) ?? ownQuestion(id)

// A topic's next step. By topic opens the Question Bank filtered to those questions; the next step
// (coach) opens the first of them with the Coach drilling it.
export function topicAction(
  t: TopicGrade,
  drills: Record<string, DrillRecord>,
  coach = false,
): Action | null {
  const g = t.toGoal
  if (t.done) return null
  const drill = (
    label: string,
    reason: string,
    questions: Question[],
    patch: Partial<QuestionView>,
  ) => {
    const first =
      coach &&
      [...questions].sort((a, b) =>
        a.number.localeCompare(b.number, undefined, { numeric: true }),
      )[0]
    const view = { ...ALL, yours: true, topic: t.topic, ...patch }
    return {
      label,
      reason,
      to: first ? questionsUrl(view, first.number, true) : questionsUrl(view),
    }
  }
  const questions = (n: number) => (n === 1 ? 'question' : 'questions')
  // Steps 1 and 2 need no Frequency filter: the topic on Your list is its always- and usually-asked
  // questions (at Comprehensive depth its sometimes-asked ones too, after them).
  // 1. Practice the always- and usually-asked questions not done yet.
  if (g.more > 0)
    return drill(
      'Practice',
      `${g.more} always- or usually-asked ${questions(g.more)} left to practice.`,
      t.untested,
      { scores: ['none'] },
    )
  // 2. Raise the average, worst first.
  if (g.needsStrength) {
    if (t.low.length)
      return drill(
        `Redo ${t.low.length} under 5`,
        `${t.low.length} ${questions(t.low.length)} scored under 5. Redo them to raise your average.`,
        t.low,
        { scores: ['0-4'] },
      )
    if (t.mid.length)
      return drill(
        `Redo ${t.mid.length} scored 5–7`,
        `${t.mid.length} ${questions(t.mid.length)} scored 5–7. Redo them to raise your average.`,
        t.mid,
        { scores: ['5-7'] },
      )
    // Everything's 8+ but the average is short: the lowest-scoring one first.
    const lowest = [...t.practicedQuestions].sort(
      (a, b) => (lastScore(drills[a.id]) ?? 0) - (lastScore(drills[b.id]) ?? 0),
    )
    return {
      label: `Raise to ${g.strength}+`,
      reason: `Your average is under ${g.strength}. Start with your lowest score.`,
      to: questionsUrl(
        { ...ALL, yours: true, topic: t.topic },
        coach ? lowest[0]?.number : undefined,
        true,
      ),
    }
  }
  // 3. At Comprehensive depth, some of the sometimes-asked ones.
  if (g.extraMore > 0)
    return drill(
      'Practice',
      `${g.extraMore} sometimes-asked ${questions(g.extraMore)} left to practice.`,
      t.extraUntested,
      { tiers: ['sometimes'], scores: ['none'] },
    )
  return null
}

const DAY = 86_400_000
const LOGGED: Record<Progress['log'][number]['type'], string> = {
  star: 'starred',
  unstar: 'unstarred',
  mastered: 'marked Mastered',
  weak: 'marked Weak',
  untag: 'cleared the tag on',
  note: 'wrote a note on',
  reveal: 'read the answer to',
  'set-add': 'added to a set',
  'set-remove': 'removed from a set',
  'set-delete': 'deleted a set',
  'mine-delete': 'deleted their own question',
}

// The facts the AI picks from, all taken from what's saved: goals, level, each topic, recent
// practice, weak spots, and the last 20 things done (drills with their scores, study, mocks, and
// the logged actions), newest first.
export function learnerSummary(
  card: Card,
  progress: Progress,
  role: Role,
  goals: Goals,
  weak: Record<string, string[]> = {},
  now = Date.now(),
) {
  const number = (id: string) => questionOf(id)?.number ?? id
  const events: { at: number; did: string }[] = [
    ...Object.entries(progress.drills).flatMap(([id, r]) =>
      (r.attempts ?? []).map((a) => ({
        at: a.at,
        did: `answered ${number(id)} (${chapterOf({ id }) ?? 'own question'})${a.points.length ? `, scored ${lastScore({ ...r, attempts: [a] })}/10` : ''}`,
      })),
    ),
    ...Object.entries(progress.sessions).flatMap(([lessonId, concepts]) =>
      Object.values(concepts).map((c) => ({
        at: c.at,
        did: `studied ${findLesson(lessonId)?.lesson.title ?? lessonId}: ${c.status}`,
      })),
    ),
    ...Object.values(progress.mocks).map((m) => ({
      at: m.updatedAt,
      did: `${m.done ? 'finished' : 'left unfinished'} a mock interview (${mockTitle(m)})`,
    })),
    ...progress.log.map((e) => ({
      at: e.at,
      did: `${LOGGED[e.type]} ${e.type === 'set-delete' ? '' : number(e.id)}`.trim(),
    })),
  ]
  const week = practiceStats(progress, 7, now)
  return {
    role,
    today: dayKey(now),
    interviewDate: goals.interviewDate,
    daysToInterview: goals.interviewDate ? daysUntil(goals.interviewDate) : null,
    weeklyGoal: goals.weeklyGoal,
    practicedThisWeek: practiceThisWeek(progress, now),
    last7Days: {
      answered: week.answered,
      conceptsStudied: week.concepts,
      activeDays: week.activeDays,
    },
    streakDays: week.streak,
    daysSinceLastPractice: week.sinceLast,
    level: card.overall.level,
    listPracticed: `${card.overall.practiced} of ${card.overall.total}`,
    averageScore: card.overall.strength === null ? null : +card.overall.strength.toFixed(1),
    topics: card.topics.map((t) => ({
      topic: t.topic,
      level: t.graded ? (t.practiced ? t.level : 'not tested') : 'not graded',
      practiced: t.graded
        ? `${t.practiced} of ${t.total} always- or usually-asked`
        : `${t.extraPracticed} of ${t.extra} sometimes-asked`,
      average: t.graded && t.strength !== null ? +t.strength.toFixed(1) : null,
    })),
    weakSpots: Object.values(weak).flat().slice(0, 10),
    placementTest:
      progress.placement?.role !== role
        ? 'not taken'
        : progress.placement.finishedAt
          ? 'finished'
          : 'in progress',
    recent: events
      .sort((a, b) => b.at - a.at)
      .slice(0, 20)
      .map((e) => ({ daysAgo: Math.floor((now - e.at) / DAY), did: e.did })),
  }
}

// The AI's pick for these steps and facts, kept in this browser under a hash of the request: reused
// for a day while it stays the same (ten minutes when the AI wasn't available), asked again once it
// changes. No pick (null) means the rule-based step.
const CACHE = 'next-step-ai'
type Pick = { id: string; reason: string } | null
export const requestBody = (steps: Step[], learner: object) =>
  JSON.stringify({
    candidates: steps.map(({ id, title, detail }) => ({ id, title, detail })),
    learner,
  })
const hash = (s: string) =>
  [...s].reduce((h, c) => Math.imul(h ^ c.charCodeAt(0), 16777619) >>> 0, 2166136261).toString(36)

function cachedPick(body: string): { pick: Pick } | null {
  try {
    const c = JSON.parse(localStorage.getItem(CACHE) ?? 'null') as {
      key: string
      at: number
      pick: Pick
    } | null
    if (!c || c.key !== hash(body) || !Number.isFinite(c.at) || c.at < 0 || c.at > Date.now())
      return null
    const offered: unknown = JSON.parse(body).candidates
    const valid =
      c.pick === null ||
      (typeof c.pick?.id === 'string' &&
        typeof c.pick.reason === 'string' &&
        c.pick.reason.trim().length > 0 &&
        c.pick.reason.length <= 300 &&
        Array.isArray(offered) &&
        offered.some((item) => item?.id === c.pick!.id))
    return valid && Date.now() - c.at < (c.pick ? DAY : 600_000) ? c : null
  } catch {
    return null
  }
}

// Asks the server (a requestBody), keeping a reply only if it names one of the steps offered, with
// a reason.
export async function askNextStep(body: string): Promise<Pick> {
  const hit = cachedPick(body)
  if (hit) return hit.pick
  let pick: Pick = null
  try {
    const res = await ownerFetch('/api/plan/next', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body,
      signal: AbortSignal.timeout(30_000),
    })
    const reply = res.ok ? ((await res.json()) as { id?: unknown; reason?: unknown }) : null
    const reason = typeof reply?.reason === 'string' ? reply.reason.trim().slice(0, 300) : ''
    const offered = (JSON.parse(body) as { candidates: { id: string }[] }).candidates
    if (reason && offered.some((c) => c.id === reply?.id))
      pick = { id: reply!.id as string, reason }
  } catch {
    // No server, no key, offline or too slow: the rule-based step stays.
  }
  try {
    localStorage.setItem(CACHE, JSON.stringify({ key: hash(body), at: Date.now(), pick }))
  } catch {
    // Storage can be blocked; it's asked again next time.
  }
  return pick
}

// The step to show: the AI's pick with its reason (at once when it's cached), else the rule-based
// one, which also shows while the AI is asked. Asked a second after the request settles (the weak
// spots load on demand), not on every render.
export function useRecommendedStep(steps: Step[], learner: object): Step & { reason?: string } {
  const body = requestBody(steps, learner)
  const [asked, setAsked] = useState<{ body: string; pick: Pick } | null>(null)
  useEffect(() => {
    if (cachedPick(body)) return
    let live = true
    const timer = setTimeout(
      () => void askNextStep(body).then((pick) => live && setAsked({ body, pick })),
      1000,
    )
    return () => {
      live = false
      clearTimeout(timer)
    }
  }, [body])
  const pick = asked?.body === body ? asked.pick : cachedPick(body)?.pick
  const chosen = pick && steps.find((s) => s.id === pick.id)
  return chosen ? { ...chosen, reason: pick.reason } : steps[0]
}
