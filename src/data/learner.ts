import { practiceDays, practiceStats, practiceThisWeek, streaks } from './activity'
import { MOCKS } from './behavioral'
import type { Role } from './curriculum'
import { dayKey } from './dayKey'
import { CONCEPTS, conceptsUnderstood, focusAreas } from './focus'
import { currentStage, stages } from './path'
import { testItems, testTopics } from './placement'
import { planApplies, planWeek, weekItems } from './plan'
import {
  conversationsFor,
  lastScore,
  mocksByDate,
  mockTitle,
  ownQuestion,
  type Progress,
} from './progress'
import { chapterOf, questionById } from './questionIndex'
import { bandLabel, bandOf } from './questionMeta'
import { readiness } from './readiness'
import { findLesson } from './sessions'
import { syllabusFor } from './syllabus'
import { daysUntil, type Goals } from '@/lib/goals'

// The student model: the one compact picture of the student that every AI turn gets, so replies
// are tailored to them (the next step, the study tutor, the drill coach, the mock interviewer and
// the week planner; server/learner.ts puts it in their prompts). Built from saved progress at send
// time and never stored: there are no accounts, and the browser is the only copy. It carries
// bands (Shaky, Almost There, Nailed It), counts and dates, never 0-10 scores, and nothing that
// names the student.

// The JSON stays under this many characters for any student: the lists shrink to fit.
export const MAX_MODEL = 6000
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

// Whole days back, never negative (a clock change can date something slightly ahead).
const ago = (at: number, now: number) => Math.max(0, Math.floor((now - at) / DAY))
const questionOf = (id: string) => questionById(id) ?? ownQuestion(id)
const average = (scores: number[]) =>
  scores.length ? bandLabel(scores.reduce((a, b) => a + b, 0) / scores.length) : null

// The things done, newest first: drills with how they went, study, mocks and the logged actions.
function recent(progress: Progress, now: number) {
  const number = (id: string) => questionOf(id)?.number ?? id
  const events: { at: number; did: string }[] = [
    ...Object.entries(progress.drills).flatMap(([id, r]) =>
      (r.attempts ?? []).map((a) => ({
        at: a.at,
        did: `answered ${number(id)} (${chapterOf({ id }) ?? 'own question'})${a.points.length ? `, went ${bandLabel(lastScore({ ...r, attempts: [a] }))}` : ''}`,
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
  return events
    .sort((a, b) => b.at - a.at)
    .slice(0, 15)
    .map((e) => ({ daysAgo: ago(e.at, now), did: e.did }))
}

// Study sessions worked on, from the saved marks and conversations: done once every concept is
// understood, otherwise in progress; the latest first.
function study(progress: Progress) {
  const touched = new Set([
    ...Object.keys(progress.sessions),
    ...Object.values(progress.conversations).map((c) => c.lessonId),
  ])
  const sessions = [...touched].flatMap((id) => {
    const lesson = findLesson(id)?.lesson
    if (!lesson) return []
    const marks = progress.sessions[id] ?? {}
    const items = syllabusFor(id)
    const done = items.length > 0 && items.every((i) => marks[i.id]?.status === 'understood')
    const last = Math.max(
      0,
      ...Object.values(marks).map((m) => m.at),
      ...conversationsFor(progress, id).map((c) => c.updatedAt),
    )
    return [{ title: lesson.title, done, last }]
  })
  return {
    completed: sessions.filter((s) => s.done).length,
    inProgress: sessions
      .filter((s) => !s.done)
      .sort((a, b) => b.last - a.last)
      .map((s) => s.title),
  }
}

export function learnerModel(role: Role, progress: Progress, goals: Goals, now = Date.now()) {
  const { drills } = progress
  const r = readiness(role, progress)
  const path = stages(r, drills)
  const bands = Object.values(drills).map((d) => bandOf(lastScore(d)))
  const week = practiceStats(progress, 7, now)
  const run = streaks(practiceDays(progress), now)
  const sessions = study(progress)
  const lessons = [...new Set(Object.values(CONCEPTS).flatMap((c) => c.lessons))]
  const understood = conceptsUnderstood(lessons, drills, progress.sessions)
  const plan = planApplies(progress.plan, role, goals.interviewDate) ? progress.plan! : null
  const at = plan ? planWeek(plan, now) : 0
  const items = plan ? weekItems(plan, at, progress) : []
  const test = progress.placement?.role === role ? progress.placement : undefined
  const finished = mocksByDate(progress).filter((m) => m.done)

  const model = {
    role,
    today: dayKey(now),
    interviewDate: goals.interviewDate,
    daysToInterview: goals.interviewDate ? daysUntil(goals.interviewDate, now) : null,
    ...(goals.bank ? { bank: goals.bank } : {}),
    weeklyGoal: goals.weeklyGoal,
    practicedThisWeek: practiceThisWeek(progress, now),
    questions: {
      drilled: bands.filter((b) => b !== 'none').length,
      attempts: Object.values(drills).reduce((n, d) => n + (d.attempts?.length ?? 0), 0),
      shaky: bands.filter((b) => b === 'shaky').length,
      almostThere: bands.filter((b) => b === 'almost').length,
      nailedIt: bands.filter((b) => b === 'nailed').length,
      // The role's always- and often-asked technical questions: how many are drilled.
      prepDrilled: r.technical.practiced,
      prepTotal: r.technical.total,
    },
    level: r.technical.level,
    average: r.technical.strength === null ? null : bandLabel(r.technical.strength),
    ready: r.ready,
    path: {
      current: currentStage(path)?.name ?? null,
      stages: path.map((s) => ({ name: s.name, done: s.done, status: s.status })),
    },
    topics: r.card.topics.map((t) => ({
      topic: t.topic,
      level: t.practiced ? t.level : 'not tested',
      drilled: t.practiced,
      of: t.total,
      // Only the bands that have questions, to keep it short.
      ...Object.fromEntries(
        Object.entries({
          shaky: t.low.length,
          almostThere: t.mid.length,
          nailedIt: t.practiced - t.low.length - t.mid.length,
        }).filter(([, n]) => n > 0),
      ),
    })),
    weakConcepts: focusAreas(drills, {}, progress.sessions)
      .concepts.slice(0, 10)
      .map((c) => ({ concept: c.concept.title, missedIn: c.missedIn.length })),
    conceptsUnderstood: `${understood.understood} of ${understood.total}`,
    study: { completed: sessions.completed, inProgress: sessions.inProgress.slice(0, 5) },
    mocks: {
      finished: finished.length,
      passed: Object.fromEntries(MOCKS.map((k) => [k, r.mocks[k].passed])),
      latest: finished.slice(0, 3).map((m) => ({
        title: mockTitle(m),
        average: average(m.rounds.flatMap((x) => x.answers.map((a) => a.score))),
        daysAgo: ago(m.updatedAt, now),
      })),
    },
    streak: run,
    daysSinceLastPractice: week.sinceLast === null ? null : Math.max(0, week.sinceLast),
    last7Days: {
      answered: week.answered,
      conceptsStudied: week.concepts,
      activeDays: week.activeDays,
    },
    studyPlan: plan && {
      week: `${at + 1} of ${plan.weeks.length}`,
      focus: plan.weeks[at].focus,
      thisWeek: `${items.filter((i) => i.done).length} of ${items.length} done`,
    },
    placementTest: !test ? 'not taken' : test.finishedAt ? 'finished' : 'in progress',
    ...(test?.finishedAt
      ? {
          placementTopics: testTopics(testItems(test, drills)).map((t) => ({
            topic: t.topic,
            right: t.right,
            partly: t.partly,
            wrong: t.wrong,
          })),
        }
      : {}),
    recent: recent(progress, now),
  }

  // Lists shrink together until it fits, so every fact keeps at least its first entries.
  for (let max = 15; max > 0 && JSON.stringify(model).length > MAX_MODEL; max--) {
    model.recent = model.recent.slice(0, max)
    model.weakConcepts = model.weakConcepts.slice(0, max)
    model.mocks.latest = model.mocks.latest.slice(0, max)
    model.study.inProgress = model.study.inProgress.slice(0, max)
    if (model.placementTopics) model.placementTopics = model.placementTopics.slice(0, max)
  }
  return model
}
export type LearnerModel = ReturnType<typeof learnerModel>
