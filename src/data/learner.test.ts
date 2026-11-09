import { afterEach, expect, test } from 'vitest'
import { planRequest } from './plan'
import { checkRequest } from './planSchema'
import { checkLearner } from './learnerSchema'
import { learnerModel, MAX_MODEL } from './learner'
import { CHAPTERS, ROLES } from './curriculum'
import { loadDemoProgress } from './demo'
import { CONCEPTS } from './focus'
import {
  currentProgress,
  recordDrill,
  replaceProgress,
  resetProgress,
  type MockInterview,
} from './progress'
import { TOPIC_QUESTIONS } from './questionIndex'
import { syllabusFor } from './syllabus'
import { dayKey } from './dayKey'
import type { Goals } from '@/lib/goals'

afterEach(() => resetProgress())

const NO_DATE: Goals = { interviewDate: null, bank: '', weeklyGoal: 20 }
const DAY = 86_400_000

// Every key and string in the model, to check it carries bands and no 0-10 scores.
const walk = (
  x: unknown,
  out: { keys: string[]; strings: string[] } = { keys: [], strings: [] },
) => {
  if (typeof x === 'string') out.strings.push(x)
  else if (Array.isArray(x)) x.forEach((v) => walk(v, out))
  else if (x && typeof x === 'object')
    for (const [k, v] of Object.entries(x)) {
      out.keys.push(k)
      walk(v, out)
    }
  return out
}
const BANDS = ['Shaky', 'Almost There', 'Nailed It']
const expectBandsOnly = (model: object) => {
  const { keys, strings } = walk(model)
  expect(keys.filter((k) => /score/i.test(k))).toEqual([])
  // Every "average" is a band (or null), and no string holds a decimal like "7.5"
  for (const [k, v] of Object.entries(model))
    if (k === 'average') expect([null, ...BANDS]).toContain(v)
  expect(strings.filter((s) => /\d\.\d|out of 10|\/10/.test(s))).toEqual([])
}

// A student who has done everything a lot: every list at its longest.
function heavy(role: (typeof ROLES)[number], now: number): Goals {
  const drills: ReturnType<typeof currentProgress>['drills'] = {}
  const questions = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c]).slice(0, 900)
  for (const [i, x] of questions.entries()) {
    const n = (x.keyPoints ?? []).filter((p) => !/^Watch out:/i.test(p)).length || 4
    const attempts = [0, 1, 2].map((k) => ({
      at: now - (i * 3 + k) * 3_600_000,
      verdict: 'needs-work' as const,
      points: Array.from({ length: n }, (_, j) => (j < (i + k) % 3 ? 'hit' : 'missed')) as (
        'hit' | 'missed'
      )[],
    }))
    drills[x.id] = { verdict: 'needs-work', at: attempts.at(-1)!.at, attempts }
  }
  const sessions: ReturnType<typeof currentProgress>['sessions'] = {}
  for (const lesson of new Set(Object.values(CONCEPTS).flatMap((c) => c.lessons)))
    sessions[lesson] = Object.fromEntries(
      syllabusFor(lesson).map((c, j) => [
        c.id,
        { status: j % 3 ? ('shaky' as const) : ('understood' as const), at: now - j * DAY },
      ]),
    )
  const topics = CHAPTERS.slice(0, 6)
  const mocks: Record<string, MockInterview> = Object.fromEntries(
    [0, 1, 2, 3, 4].map((i) => [
      `m${i}`,
      {
        id: `m${i}`,
        role,
        setup: {
          mix: 'technical',
          topics,
          source: 'all',
          difficulty: 'adaptive',
          length: 'superday',
        },
        startedAt: now - i * DAY - 3_600_000,
        updatedAt: now - i * DAY,
        done: true,
        target: 'medium',
        rounds: [
          {
            turns: [],
            answers: questions.slice(0, 8).map((x) => ({
              number: x.number,
              asked: x.q,
              score: 3 + i,
              takeaway: 'x',
            })),
          },
        ],
      } as MockInterview,
    ]),
  )
  const interviewDate = dayKey(now + 40 * DAY)
  replaceProgress({
    ...currentProgress(),
    drills,
    sessions,
    mocks,
    placement: {
      role,
      items: questions.slice(0, 50).map((x) => x.id),
      startedAt: now - 30 * DAY,
      finishedAt: now - 29 * DAY,
      byRules: 0,
    },
    plan: {
      summary: 'A plan.',
      weeks: Array.from({ length: 6 }, () => ({
        focus: 'Valuation, M&A',
        sessions: [],
        questions: questions.slice(0, 5).map((x) => x.number),
        mocks: [],
      })),
      role,
      interviewDate,
      weeklyGoal: 50,
      start: dayKey(now - 7 * DAY),
      createdAt: now - 7 * DAY,
      by: 'ai',
    },
    log: Array.from({ length: 60 }, (_, i) => ({
      at: now - i * 60_000,
      type: 'star' as const,
      id: questions[i].id,
    })),
  })
  return { interviewDate, bank: 'Goldman Sachs Investment Banking Division', weeklyGoal: 50 }
}

test.each(ROLES)('the demo student for %s fits, is JSON, and holds bands only', (role) => {
  loadDemoProgress(role)
  const model = learnerModel(role, currentProgress(), NO_DATE)
  const text = JSON.stringify(model)
  expect(text.length).toBeLessThanOrEqual(MAX_MODEL)
  expect(checkLearner(JSON.parse(text))).not.toBeNull()
  expectBandsOnly(model)
  expect(model).toMatchObject({
    role,
    interviewDate: null,
    daysToInterview: null,
    weeklyGoal: 20,
    placementTest: 'not taken',
    studyPlan: null,
  })
  const q = model.questions
  expect(q.drilled).toBeGreaterThan(0)
  expect(q.shaky + q.almostThere + q.nailedIt).toBe(q.drilled)
  expect(q.prepDrilled).toBeLessThanOrEqual(q.prepTotal)
  expect(model.topics.length).toBeGreaterThan(0)
  expect(model.path.stages).toHaveLength(5)
  expect(model.mocks.finished).toBe(1)
  expect(model.mocks.latest[0].average).toEqual(
    expect.stringMatching(/Shaky|Almost There|Nailed It/),
  )
  expect(model.study.completed).toBeGreaterThan(0)
  expect(model.recent.length).toBeGreaterThan(0)
})

test('a new student has an honest, empty model', () => {
  const model = learnerModel(ROLES[0], currentProgress(), NO_DATE)
  expect(JSON.stringify(model).length).toBeLessThanOrEqual(MAX_MODEL)
  expect(model.questions).toMatchObject({ drilled: 0, attempts: 0, shaky: 0, nailedIt: 0 })
  expect(model).toMatchObject({
    ready: false,
    daysSinceLastPractice: null,
    weakConcepts: [],
    recent: [],
    mocks: { finished: 0, latest: [] },
    study: { completed: 0, inProgress: [] },
    streak: { current: 0, longest: 0 },
  })
  expect(model.path.current).toBe('Your Story')
  expect(model.topics.every((t) => t.level === 'not tested' && t.drilled === 0)).toBe(true)
  expect(model).not.toHaveProperty('bank')
})

test('what the student did shows as bands, counts and days', () => {
  recordDrill('acc-statements-001', { verdict: 'almost', points: ['hit', 'missed'] })
  const model = learnerModel(ROLES[0], currentProgress(), {
    interviewDate: dayKey(Date.now() + 10 * DAY),
    bank: 'Evercore',
    weeklyGoal: 30,
  })
  expect(model).toMatchObject({
    bank: 'Evercore',
    daysToInterview: 10,
    weeklyGoal: 30,
    questions: { drilled: 1, attempts: 1, shaky: 1 },
    daysSinceLastPractice: 0,
    last7Days: { answered: 1, activeDays: 1 },
    streak: { current: 1, longest: 1 },
  })
  expect(model.recent[0]).toEqual({
    daysAgo: 0,
    did: expect.stringMatching(/^answered \S+ \(Accounting\), went Shaky$/),
  })
  expect(model.topics.find((t) => t.topic === 'Accounting')).toMatchObject({
    drilled: 1,
    shaky: 1,
    level: expect.any(String),
  })
  expectBandsOnly(model)
})

test('the days it says were active are the days that count toward the streak', () => {
  const now = new Date(2026, 9, 9, 12).getTime()
  // Practice that left no attempts behind: days saved as they happened, and a daily game
  replaceProgress({
    ...currentProgress(),
    days: { '2026-10-07': true, '2026-10-08': true, '2026-10-01': true },
    games: { 'order-up:2026-10-09': { at: now, solved: true, mistakes: 0 } },
  })
  const model = learnerModel(ROLES[0], currentProgress(), NO_DATE, now)
  // The 1st is more than a week back
  expect(model.last7Days).toEqual({ answered: 0, conceptsStudied: 0, activeDays: 3 })
  expect(model.streak).toEqual({ current: 3, longest: 3 })
  expect(model.daysSinceLastPractice).toBe(0)
})

test('a student with everything to show still fits, every list trimmed', () => {
  const now = Date.now()
  const goals = heavy(ROLES[0], now)
  const full = learnerModel(ROLES[0], currentProgress(), goals, now)
  const text = JSON.stringify(full)
  expect(text.length).toBeLessThanOrEqual(MAX_MODEL)
  expect(checkLearner(JSON.parse(text))).not.toBeNull()
  expectBandsOnly(full)
  // The lists are full-sized or trimmed, never missing
  expect(full.recent.length).toBeGreaterThan(0)
  expect(full.weakConcepts.length).toBeGreaterThan(0)
  expect(full.mocks.latest.length).toBeGreaterThan(0)
  expect(full.studyPlan).toMatchObject({ week: '2 of 6' })
  expect(full.placementTest).toBe('finished')
  expect(full.questions.drilled).toBeGreaterThan(500)
})

test.each(ROLES)('the heaviest student for %s fits', (role) => {
  const now = Date.now()
  const goals = heavy(role, now)
  const text = JSON.stringify(learnerModel(role, currentProgress(), goals, now))
  expect(text.length).toBeLessThanOrEqual(MAX_MODEL)
})

test('a plan request may carry the model; a bad one is not a plan request', () => {
  const today = dayKey(Date.now())
  const req = planRequest(
    ROLES[0],
    { interviewDate: dayKey(Date.now() + 14 * DAY), bank: '', weeklyGoal: 20 },
    currentProgress(),
    today,
  )
  const learner = learnerModel(ROLES[0], currentProgress(), NO_DATE)
  expect(checkRequest(req)).toEqual(req)
  expect(checkRequest({ ...req, learner })).toEqual({ ...req, learner })
  for (const bad of [[], 'x', { notes: 'x'.repeat(9000) }, { a: { b: { c: { d: { e: {} } } } } }])
    expect(checkRequest({ ...req, learner: bad })).toBeNull()
  expect(checkRequest({ ...req, extra: 1 })).toBeNull()
  expect(checkRequest(null)).toBeNull()
})
