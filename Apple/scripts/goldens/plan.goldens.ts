import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { format, resolveConfig } from 'prettier'
import { test, vi } from 'vitest'
import { CHAPTERS, CURRICULA, ROLES } from '@/data/curriculum'
import type { PointResult, Verdict } from '@/data/drill'
import { conceptsOf } from '@/data/focus'
import { selectTest } from '@/data/placement'
import type { PlanRequest } from '@/data/planSchema'
import type { Attempt, DrillRecord, MockInterview, Placement, StudyPlan } from '@/data/progress'
import { questionById } from '@/data/questions'
import { yourListFlat } from '@/data/relevance'
import {
  buildPlan,
  formatDay,
  planRequest,
  planStale,
  planWeek,
  rulePlan,
  weekItems,
} from '@/data/plan'

// Real outputs of src/data/plan.ts for the native parity test (Apple/Tests/PlanTests.swift):
// planRequest over seeded progress for every role, the rules plan, buildPlan's saved summary and
// source when the AI is unavailable, when it returns a plan that passes every check and when its
// plan fails one, and each plan's week items and next item. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/plan.vitest.config.ts
const out = async (name: string, data: unknown) => {
  const filepath = fileURLToPath(new URL(name, import.meta.url))
  const options = await resolveConfig(filepath)
  writeFileSync(filepath, await format(JSON.stringify(data), { ...options, filepath }))
}

// mulberry32, so the histories are the same on every run.
const rng = (seed: number) => () => {
  seed = (seed + 0x6d2b79f5) | 0
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed)
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296
}

const TODAY = '2026-10-15'
// Days to the interview: today (one week, no mock), a few days, and up to past the 12-week cap.
const AHEAD = [0, 3, 9, 20, 34, 55, 83, 120]
const addDays = (k: number) => {
  const d = new Date(Date.UTC(2026, 9, 15 + k))
  return d.toISOString().slice(0, 10)
}
const lessons = CHAPTERS.flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons.map((l) => l.id)))
const T0 = 1_780_000_000_000

const scenario = (seed: number) => {
  const r = rng(seed)
  const pick = <T>(xs: readonly T[]) => xs[Math.floor(r() * xs.length)]
  const role = ROLES[seed % ROLES.length]
  let clock = T0
  const tick = () => (clock += 1 + Math.floor(r() * 5000))
  const drills: Record<string, DrillRecord> = {}
  const drill = (id: string, at: number, missRate: number) => {
    const x = questionById(id)
    if (!x) return
    const points: PointResult[] = conceptsOf(x).map(() => {
      const v = r()
      return v < missRate ? 'missed' : v < missRate * 1.6 ? 'partial' : 'hit'
    })
    const helped = r() < 0.08
    const verdict: Verdict =
      points.every((p) => p === 'hit') && !helped ? 'ready' : r() < 0.5 ? 'almost' : 'needs-work'
    const attempt: Attempt = { at, verdict, points }
    if (helped) attempt.helped = true
    const was = drills[id]
    drills[id] = { verdict, at, attempts: [...(was?.attempts ?? []), attempt].slice(-6) }
  }
  // Practice before the test, on the role's list.
  const list = yourListFlat(role)
  const missRate = r() * 0.7
  for (let n = 0; n < Math.floor(r() * 40); n++) drill(pick(list).id, tick(), missRate)
  const items = selectTest(role, drills)
  const startedAt = tick()
  // Some of the test answered, and the rest left (a test stopped or dropped topics).
  const answered = r()
  for (const id of items) if (r() < answered) drill(id, tick(), r() * 0.9)
  const placement: Placement = { role, items, startedAt, byRules: 0 }
  if (r() < 0.85) placement.finishedAt = tick()
  // Now and then the latest test is another role's, so it's ignored.
  if (r() < 0.15) placement.role = ROLES[(seed + 1) % ROLES.length]
  const sessions: Record<string, Record<string, { status: 'understood' | 'shaky'; at: number }>> =
    {}
  const concepts = [...new Set(list.flatMap(conceptsOf))]
  for (let n = 0; n < Math.floor(r() * 8); n++) {
    const lesson = pick(lessons)
    sessions[lesson] ??= {}
    sessions[lesson][pick(concepts)] = { status: r() < 0.5 ? 'understood' : 'shaky', at: tick() }
  }
  // Some seeds have finished mocks (planRequest asks for the kinds not yet passed): a behavioral
  // one passed, or a technical one that fell short.
  const mocks: Record<string, MockInterview> = {}
  if (seed % 3 === 0 || seed % 5 === 0) {
    const technical = seed % 5 === 0
    mocks.m1 = {
      id: 'm1',
      role,
      setup: { mix: technical ? 'technical' : 'behavioral', topics: [], source: 'all', difficulty: 'adaptive', length: 'interview' },
      startedAt: T0,
      updatedAt: tick(),
      done: true,
      target: 'medium',
      rounds: [
        {
          turns: [],
          answers: Array.from({ length: 5 }, (_, i) => ({
            number: 'ACC-1',
            asked: 'Q',
            score: technical ? 4 : 8 + (i % 2),
            takeaway: '',
          })),
        },
      ],
    }
  }
  const goals = {
    interviewDate: addDays(AHEAD[seed % AHEAD.length]),
    bank: pick(['', 'Goldman Sachs', 'Lazard']),
    weeklyGoal: pick([10, 20, 30, 50]),
  }
  return { r, pick, tick, role, drills, sessions, placement, mocks, goals, drill }
}

// buildPlan with fetch answering `reply` (or failing), what it returns minus createdAt.
const built = async (req: PlanRequest, reply: unknown) => {
  vi.stubGlobal(
    'fetch',
    vi.fn(async () =>
      reply === undefined
        ? { ok: false, json: async () => null }
        : { ok: true, json: async () => structuredClone(reply) },
    ),
  )
  const plan = await buildPlan(req)
  vi.unstubAllGlobals()
  return { summary: plan.summary, weeks: plan.weeks, by: plan.by }
}

test('plan goldens', async () => {
  const scenarios = []
  for (let seed = 1; seed <= 16; seed++) {
    const s = scenario(seed)
    const progress = {
      drills: s.drills,
      sessions: s.sessions,
      placement: s.placement,
      mocks: s.mocks,
    } as Parameters<typeof planRequest>[2]
    const request = planRequest(s.role, s.goals, progress, TODAY)
    const rules = rulePlan(request)
    // The native test rebuilds both replies the same way.
    const good = { summary: 'Your plan, weakest topics first.', weeks: rules.weeks }
    const firstNumber = request.questions[0]?.number
    // A plan the check refuses: a question twice.
    const bad = firstNumber
      ? {
          summary: 'Your plan.',
          weeks: rules.weeks.map((w, i) => ({
            ...w,
            questions: i === 0 ? [...w.questions, firstNumber] : w.questions,
          })),
        }
      : { summary: 'Your plan.', weeks: [] }
    const failed = await built(request, undefined)
    const ai = await built(request, good)
    const refused = await built(request, bad)
    // The plan as saved, with practice after it was made, for its items and next item.
    const createdAt = s.tick()
    const plan: StudyPlan = {
      ...failed,
      role: s.role,
      interviewDate: request.interviewDate,
      weeklyGoal: request.weeklyGoal,
      start: TODAY,
      createdAt,
      by: 'rules',
    }
    const later = structuredClone({ drills: s.drills, sessions: s.sessions })
    // Only what changed after the plan was made goes in the JSON.
    const changed: { drills: Record<string, DrillRecord>; sessions: typeof s.sessions } = {
      drills: {},
      sessions: {},
    }
    const r = s.r
    for (const w of plan.weeks) {
      for (const n of w.questions) {
        const x = request.questions.find((q) => q.number === n)
        const id = x && yourListFlat(s.role).find((q) => q.number === n)?.id
        if (id && r() < 0.4) {
          const at = createdAt + 1 + Math.floor(r() * 1000)
          const was = later.drills[id]
          later.drills[id] = {
            verdict: 'almost',
            at,
            attempts: [...(was?.attempts ?? []), { at, verdict: 'almost', points: ['hit'] }].slice(
              -6,
            ),
          }
          changed.drills[id] = later.drills[id]
        }
      }
      for (const id of w.sessions) {
        if (r() < 0.5) {
          later.sessions[id] ??= {}
          later.sessions[id]['golden-concept'] = {
            status: r() < 0.7 ? 'understood' : 'shaky',
            at: r() < 0.8 ? createdAt + 5 : createdAt - 5,
          }
          changed.sessions[id] = { 'golden-concept': later.sessions[id]['golden-concept'] }
        }
      }
    }
    const laterProgress = { ...progress, ...later } as Parameters<typeof weekItems>[2]
    // `now` as local noon `days` after the plan's start, so the native test can rebuild it in its
    // own time zone.
    const next = [-3, 0, 6, 7, 13, 20, 40, 90].map((days) => {
      const now = new Date(2026, 9, 15 + days, 12).getTime()
      return { days, week: planWeek(plan, now) }
    })
    scenarios.push({
      role: s.role,
      goals: s.goals,
      progress,
      request,
      rules,
      failed,
      ai,
      refused,
      createdAt,
      changed,
      weekItems: plan.weeks.map((_, i) => weekItems(plan, i, laterProgress)),
      // Whether the plan lists a question no longer on the role's path.
      stale: planStale(plan, s.role),
      next,
    })
  }

  // Requests made up to reach each branch: one week with too many to fit (more than 50 a week),
  // exactly one left out (singular), many sessions (more than 2 a week), nothing to do.
  const base = scenarios.find((x) => x.role === 'Investment Banking')!.request
  const always = base.questions.filter((q) => q.stage === 'core' && !q.test)
  const session = (i: number) => ({
    id: lessons[i],
    title: `Session ${i}`,
    topic: CHAPTERS[i % CHAPTERS.length],
    weak: ['A concept'],
  })
  const synthetic: [string, PlanRequest][] = [
    ['one week, too many', { ...base, interviewDate: TODAY, weeklyGoal: 50 }],
    [
      'one question left out',
      { ...base, interviewDate: TODAY, weeklyGoal: 10, questions: always.slice(0, 11), sessions: [] },
    ],
    [
      'many sessions',
      {
        ...base,
        interviewDate: addDays(20),
        weeklyGoal: 10,
        sessions: Array.from({ length: 14 }, (_, i) => session(i)),
      },
    ],
    [
      'nothing to do',
      { ...base, interviewDate: addDays(15), questions: [], sessions: [], topics: [], mocks: [] },
    ],
    [
      'one session',
      { ...base, interviewDate: addDays(15), questions: [], sessions: [session(3)], topics: [], mocks: [] },
    ],
    [
      'missed and tested',
      {
        ...base,
        interviewDate: addDays(27),
        weeklyGoal: 20,
        questions: base.questions.map((q, i) => ({
          ...q,
          test: i % 5 === 0 ? 'wrong' : i % 7 === 0 ? 'partly' : i % 11 === 0 ? 'right' : q.test,
        })),
        topics: CHAPTERS.slice(0, 6).map((topic, i) => ({
          topic,
          right: i,
          partly: (i * 2) % 3,
          wrong: 5 - i,
          stopped: i === 2,
        })),
      },
    ],
  ]
  const syntheticOut = []
  for (const [name, request] of synthetic) {
    syntheticOut.push({
      name,
      request,
      rules: rulePlan(request),
      failed: await built(request, undefined),
    })
  }

  const days = [
    '2099-11-20',
    '2026-10-15',
    '2026-02-28',
    '2026-02-29',
    '2026-02-30',
    '2026-02-31',
    '2026-04-31',
    '2026-12-31',
    '2028-02-29',
    '2026-02-32',
    '2026-13-01',
    '2026-00-10',
    '2026-01-00',
    '1999-1-1',
    'abc',
    '',
  ]
  await out('plan.json', {
    today: TODAY,
    scenarios,
    synthetic: syntheticOut,
    formatDay: days.map((d) => [d, formatDay(d)]),
  })
}, 120_000)
