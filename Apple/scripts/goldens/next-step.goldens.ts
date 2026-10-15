import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { afterAll, expect, test, vi } from 'vitest'
import { CHAPTERS, CURRICULA, ROLES } from '@/data/curriculum'
import type { PointResult } from '@/data/drill'
import { learnerSummary, nextSteps, requestBody, topicAction } from '@/data/nextStep'
import { selectTest } from '@/data/placement'
import { currentProgress, replaceProgress, resetProgress, type Progress } from '@/data/progress'
import { TOPIC_QUESTIONS } from '@/data/questions'
import { reportCard } from '@/data/readiness'
import { syllabusFor } from '@/data/syllabus'
import type { Goals } from '@/lib/goals'
import type { Depth } from '@/lib/role'

// Real outputs of src/data/nextStep.ts for the native parity test (Apple/Tests/NextStepTests.swift):
// every step the rules offer (P-21 to P-23), each topic's next step with and without the Coach
// (P-62), the learner summary the AI is sent and the request body, for a new student in every role
// and depth, the web test's student, students with unfinished work (a mock interview and a study
// session in both orders, a placement test half done or not started, a current study plan on a
// question or a session), and one whose topics reach every next step (Practice, Redo under 5,
// Redo 5–7, Raise to 8.5+, the sometimes-asked ones, and none). Each case carries the progress
// (as the web's reader kept it), weak spots (in order), goals, role, depth and time it was built
// from, so the Swift test reads the same input. Keyed records are written in id order, the order
// the native port reads them in, and every time is distinct. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/next-step.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

const NOW = Date.UTC(2026, 9, 15, 12)
const DAY = 86_400_000
const empty = (): Progress => ({
  starred: {},
  tags: {},
  drills: {},
  focus: {},
  sessions: {},
  conversations: {},
  mocks: {},
  notes: {},
  mine: {},
  sets: {},
  log: [],
})
const bank = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
const lessons = CHAPTERS.flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons))
const taught = lessons.filter((l) => syllabusFor(l.id).length > 1)
const sorted = <T>(entries: [string, T][]) =>
  Object.fromEntries(entries.sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0)))
const addDays = (k: number) => new Date(NOW + k * DAY).toISOString().slice(0, 10)
// Scores out of 10: 10, 9, 8, 6 and 3.
const POINTS: Record<number, PointResult[]> = {
  10: ['hit', 'hit'],
  9: ['hit', 'hit', 'hit', 'partial'],
  8: ['hit', 'hit', 'hit', 'hit', 'missed'],
  6: ['hit', 'hit', 'hit', 'missed', 'missed'],
  3: ['hit', 'missed', 'missed'],
}
// Times step by about 10 minutes, ten a day from six days ago, so recent practice spans several
// days; each day's fall between 11:10 and 12:50 UTC, so the local day (and the week the weekly goal
// counts) is the same anywhere from UTC-11 to UTC+11.
let first = NOW - 6 * DAY - 50 * 60_000
let perDay = 10
let step = 600_997
let n = 0
const tick = () => first + Math.floor(n / perDay) * DAY + (n++ % perDay) * step
const drill = (score: number, at = tick()) => ({
  verdict: 'almost' as const,
  at,
  asked: [],
  attempts: [{ at, verdict: 'almost' as const, points: POINTS[score] }],
})
const mock = (id: string, role: string, done: boolean, updatedAt: number) => ({
  id,
  role,
  setup: { mix: 'technical', topics: ['Valuation'], source: 'all', difficulty: 'adaptive', length: 'quick' },
  startedAt: updatedAt - 1000,
  updatedAt,
  done,
  target: 'medium',
  rounds: [{ turns: [], answers: [] }],
})
const conversation = (id: string, lessonId: string, updatedAt: number) => ({
  id,
  lessonId,
  startedAt: updatedAt - 1000,
  updatedAt,
  origin: { kind: 'session' as const },
  messages: [{ from: 'coach' as const, text: 'Hello.' }],
  current: null,
  covered: [],
})
type Weak = { lesson: string; concepts: string[] }[]
const record = (weak: Weak) => Object.fromEntries(weak.map((w) => [w.lesson, w.concepts]))

const cases: unknown[] = []
function run(name: string, role: string, depth: Depth, goals: Goals, p: Progress, weak: Weak = []) {
  vi.setSystemTime(NOW)
  replaceProgress(p)
  const progress = currentProgress()
  const card = reportCard(role as never, depth, progress.drills)
  const steps = nextSteps(card, progress, role as never, goals, record(weak))
  const learner = learnerSummary(card, progress, role as never, goals, record(weak), NOW)
  cases.push({
    name,
    role,
    depth,
    goals,
    now: NOW,
    weak,
    progress,
    steps,
    learner,
    body: requestBody(steps, learner),
    topics: card.topics.map((t) => ({
      topic: t.topic,
      action: topicAction(t, progress.drills),
      coach: topicAction(t, progress.drills, true),
    })),
  })
  return { progress, steps }
}
const noGoals: Goals = { interviewDate: null, bank: '', weeklyGoal: 20 }
const IB = 'Investment Banking'

afterAll(() => {
  vi.useRealTimers()
  resetProgress()
})

test('nextStep goldens', () => {
  vi.useFakeTimers()
  for (const role of ROLES)
    for (const depth of ['focused', 'comprehensive'] as const) run(`new ${role} ${depth}`, role, depth, noGoals, empty())

  // A date ahead and no test yet: the placement test, for 30 days, 1 day, and today.
  for (const k of [30, 1, 0]) run(`date in ${k}`, IB, 'focused', { ...noGoals, interviewDate: addDays(k) }, empty())
  // A date already passed: no placement suggestion.
  run('date passed', IB, 'focused', { ...noGoals, interviewDate: addDays(-2) }, empty())

  // The web test's student: a question marked Weak, a set holding it, an empty set, a weak spot.
  const ID = 'acc-statements-001'
  const lesson = bank.find((x) => x.id === ID)!.lesson
  const web = empty()
  web.tags = { [ID]: 'weak' }
  web.sets = sorted([
    ['set-a', { id: 'set-a', name: 'Tonight', items: [ID], at: tick() }],
    ['set-b', { id: 'set-b', name: 'Empty', items: [], at: tick() }],
  ])
  web.log = [{ at: tick(), type: 'weak', id: ID }]
  run('web test', IB, 'focused', noGoals, web, [{ lesson, concepts: ['Accruals'] }])

  // Unfinished work: a study session continued after the mock interview, a placement test half done,
  // a study plan on a question; marks, sets, an own question, study marks and logged actions.
  const role = ROLES[1]
  const s0 = taught[2], s1 = taught[9]
  const busy = empty()
  busy.mine = {
    'my-1': {
      id: 'my-1',
      number: 'MY-1',
      q: 'Why this bank?',
      a: 'An answer.',
      keyPoints: [],
      difficulty: 'medium',
      at: tick(),
    },
  }
  const picks = bank.filter((_, i) => i % 11 === 4).slice(0, 30)
  busy.drills = sorted([
    ...picks.map((x, i) => [x.id, drill([10, 9, 8, 6, 3][i % 5])] as [string, ReturnType<typeof drill>]),
    ['my-1', drill(6)],
  ])
  busy.tags = sorted([
    ...bank.slice(40, 44).map((x) => [x.id, 'weak'] as [string, 'weak']),
    ['my-1', 'weak'],
    [bank[50].id, 'mastered'],
  ])
  busy.starred = { [bank[60].id]: true }
  busy.sets = sorted(
    [0, 1, 2, 3, 4].map((i) => [
      `set-${i}`,
      { id: `set-${i}`, name: `Set ${i}`, items: i === 2 ? [] : bank.slice(i, i + 1 + i).map((x) => x.id), at: tick() },
    ]),
  )
  busy.sessions = {
    [s1.id]: { [syllabusFor(s1.id)[0].id]: { status: 'shaky', at: tick() } },
  }
  busy.log = [
    { at: tick(), type: 'star', id: bank[60].id },
    { at: tick(), type: 'note', id: 'my-1' },
    { at: tick(), type: 'set-delete', id: 'set-gone' },
    { at: tick(), type: 'reveal', id: bank[61].id },
  ]
  const items = selectTest(role as never, busy.drills)
  const startedAt = tick()
  busy.drills = sorted([
    ...Object.entries(busy.drills),
    [items[0], drill(3, tick())],
    [items[1], drill(9, tick())],
  ])
  busy.placement = { role, items, startedAt, byRules: 0 }
  const date = addDays(18)
  const planned = bank.slice(100, 104).map((x) => x.number)
  busy.plan = {
    summary: 'A plan.',
    weeks: [
      { focus: 'Accounting', sessions: [], questions: [planned[0]] },
      { focus: 'Valuation', sessions: [s0.id], questions: planned.slice(1) },
      { focus: 'Review', sessions: [], questions: [] },
    ],
    role,
    interviewDate: date,
    weeklyGoal: 20,
    start: addDays(-3),
    createdAt: NOW - 3 * DAY,
    by: 'rules',
  }
  const mockAt = tick()
  busy.mocks = sorted([
    ['mock-a', mock('mock-a', role, false, mockAt)],
    ['mock-b', mock('mock-b', role, true, tick())],
  ])
  busy.conversations = sorted([
    ['c-1', conversation('c-1', s0.id, tick())],
    ['c-2', conversation('c-2', s0.id, tick())],
  ])
  const weak: Weak = [
    { lesson: s0.id, concepts: ['One', 'Two'] },
    { lesson: taught[14].id, concepts: ['Three'] },
    { lesson: 'not-a-session', concepts: ['Four'] },
    { lesson: taught[20].id, concepts: ['Five', 'Six'] },
  ]
  const { steps } = run('busy', role, 'focused', { interviewDate: date, bank: 'Lazard', weeklyGoal: 30 }, busy, weak)
  expect(steps.map((s) => s.id).slice(0, 3)).toEqual([`study:${s0.id}`, 'mock:mock-a', 'placement'])

  // The mock interview newer than the session; the test not started; the plan's next item a session.
  const later = structuredClone(busy)
  later.mocks['mock-a'].updatedAt = tick()
  later.placement = { role, items, startedAt: tick(), byRules: 0 }
  later.plan!.weeks = [
    { focus: 'Study', sessions: [s1.id], questions: [] },
    { focus: 'Valuation', sessions: [s0.id], questions: planned },
  ]
  const second = run('mock first', role, 'focused', { interviewDate: date, bank: '', weeklyGoal: 20 }, later, weak)
  expect(second.steps.map((s) => s.id).slice(0, 4)).toEqual(['mock:mock-a', `study:${s0.id}`, 'placement', `plan:${s1.id}`])

  // A test finished, or for another role; a date tomorrow ("day").
  const finished = structuredClone(later)
  finished.placement = { role, items, startedAt, finishedAt: tick(), byRules: 2 }
  run('test finished', role, 'focused', { interviewDate: addDays(1), bank: '', weeklyGoal: 20 }, finished)
  run('test other role', ROLES[0], 'comprehensive', { interviewDate: addDays(1), bank: '', weeklyGoal: 20 }, finished)

  // Every topic's next step, at Comprehensive depth: by topic, nothing, some always- or usually-asked
  // ones, some under 5, only 5–7, all 8 (the average short), all 10 with the sometimes-asked ones
  // untried, and everything at 10.
  // Older practice, a second apart, a month ago.
  first = NOW - 30 * DAY
  perDay = Infinity
  step = 997
  n = 0
  for (const role of ROLES) {
    const card = reportCard(role as never, 'comprehensive', {})
    const ladder = empty()
    const entries: [string, ReturnType<typeof drill>][] = []
    card.topics.forEach((t, i) => {
      const core = t.untested
      const extra = t.extraUntested
      const set = (xs: typeof core, score: (j: number) => number) =>
        xs.forEach((x, j) => entries.push([x.id, drill(score(j))]))
      switch (i % 7) {
        case 1: set(core.slice(0, Math.ceil(core.length / 2)), () => 9); break
        case 2: set(core, (j) => (j === 0 ? 3 : 10)); break
        case 3: set(core, (j) => (j % 2 ? 6 : 10)); break
        case 4: set(core, () => 8); break
        case 5: set(core, () => 10); break
        case 6: set(core, () => 10); set(extra, () => 10); break
      }
    })
    ladder.drills = sorted(entries)
    run(`ladder ${role}`, role, 'comprehensive', noGoals, ladder)
    run(`ladder focused ${role}`, role, 'focused', noGoals, ladder)
  }

  // The FNV hash of the cache key, over code points (an astral one keeps its high surrogate).
  const hash = (s: string) =>
    [...s].reduce((h, c) => Math.imul(h ^ c.charCodeAt(0), 16777619) >>> 0, 2166136261).toString(36)
  const hashes = ['', 'a', '{"candidates":[],"learner":{}}', 'Équity — “quotes” 𝄞 emoji 🎉', ...cases.map((c) => (c as { body: string }).body)]
  out('next-step.json', { cases, hashes: hashes.map((text) => ({ text, hash: hash(text) })) })
})
