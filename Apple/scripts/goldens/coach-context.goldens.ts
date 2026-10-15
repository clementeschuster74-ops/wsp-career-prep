import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { afterAll, test, vi } from 'vitest'
import { CHAPTERS, CURRICULA, ROLES } from '@/data/curriculum'
import type { PointResult } from '@/data/drill'
import { currentProgress, replaceProgress, resetProgress, type Progress } from '@/data/progress'
import { TOPIC_QUESTIONS } from '@/data/questions'
import { syllabusFor } from '@/data/syllabus'
import { coachContext, MAX_CONTEXT } from '@/lib/coachContext'
import { setGoals, type Goals } from '@/lib/goals'
import { setLearner } from '@/lib/learner'
import { setDepth, setRole, type Depth } from '@/lib/role'

// Real outputs of src/lib/coachContext.ts for the native parity test
// (Apple/Tests/CoachContextTests.swift): the exact text the Coach is sent, for a new student in
// every role and depth, the web test's student, a student with an own question, a current study
// plan and Mastered marks, and one with so much saved that the lists shrink to fit 3,000
// characters. Each case carries the progress, goals, name, role, depth and time it was built from,
// so the Swift test reads the same input. Keyed records are written in id order, the order the
// native port reads them in. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/coach-context.vitest.config.ts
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
const byNumber = (n: string) => bank.find((x) => x.number === n)!
const sorted = <T>(entries: [string, T][]) =>
  Object.fromEntries(entries.sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0)))
const drill = (at: number, points: PointResult[], helped = false) => ({
  verdict: 'needs-work' as const,
  at,
  asked: [],
  attempts: [{ at, verdict: 'needs-work' as const, points, ...(helped ? { helped: true } : {}) }],
})

type Case = {
  name: string
  role: string
  depth: Depth
  goals: Goals
  learner: string
  now: number
  progress: Progress
  text: string
}
const cases: Case[] = []
function run(name: string, role: string, depth: Depth, goals: Goals, learner: string, p: Progress) {
  vi.setSystemTime(NOW)
  replaceProgress(p)
  setRole(role as never)
  setDepth(depth)
  setGoals(goals)
  setLearner({ name: learner, declined: false })
  const text = coachContext(NOW)
  cases.push({ name, role, depth, goals, learner, now: NOW, progress: currentProgress(), text })
}
const noGoals: Goals = { interviewDate: null, bank: '', weeklyGoal: 20 }

afterAll(() => {
  vi.useRealTimers()
  resetProgress()
})

test('coachContext goldens', () => {
  vi.useFakeTimers()
  for (const role of ROLES)
    for (const depth of ['focused', 'comprehensive'] as const)
      run(`new ${role} ${depth}`, role, depth, noGoals, '', empty())

  // The web test's student (coachContext.test.ts), with distinct times.
  const alex = empty()
  alex.tags = { 'ev-bridge-001': 'weak' }
  alex.starred = { 'ev-bridge-001': true }
  alex.drills = sorted([
    ['ev-bridge-001', drill(NOW - 2 * DAY, ['missed', 'hit'])],
    ['acc-statements-001', drill(NOW - DAY, ['missed', 'missed', 'hit'])],
  ])
  run('alex', 'Investment Banking', 'focused', { interviewDate: '2099-01-15', bank: 'Evercore', weeklyGoal: 30 }, 'Alex', alex)

  // An own question marked Weak, Mastered marks, and a study plan in its second week with one
  // session and one question done since it was made.
  const lessons = CHAPTERS.flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons))
  const lesson = lessons.find((l) => syllabusFor(l.id).length > 0)!
  const planned = bank.slice(0, 4).map((x) => x.number)
  const role = ROLES[1]
  const plan = empty()
  plan.mine = {
    'my-1': {
      id: 'my-1',
      number: 'MY-1',
      q: 'Walk me through how you would value a private company with no comparable peers at all, and why?',
      a: 'An answer.',
      keyPoints: [],
      difficulty: 'medium',
      at: NOW - 9 * DAY,
    },
  }
  plan.tags = sorted([
    ['my-1', 'weak'],
    [bank[10].id, 'mastered'],
    [bank[11].id, 'mastered'],
  ])
  plan.drills = sorted([
    [byNumber(planned[1]).id, drill(NOW - 3 * DAY, ['hit', 'partial', 'missed'])],
    ['my-1', drill(NOW - 4 * DAY, ['missed', 'missed'], true)],
  ])
  plan.sessions = { [lesson.id]: { [syllabusFor(lesson.id)[0].id]: { status: 'understood', at: NOW - 5 * DAY } } }
  plan.plan = {
    summary: 'A plan.',
    weeks: [
      { focus: 'Accounting', sessions: [], questions: [planned[0]] },
      { focus: 'Valuation, then a mock interview', sessions: [lesson.id, 'not-a-session'], questions: planned.slice(1) },
      { focus: 'Keep your scores fresh', sessions: [], questions: [] },
    ],
    role,
    interviewDate: '2026-11-02',
    weeklyGoal: 20,
    start: '2026-10-05',
    createdAt: NOW - 10 * DAY,
    by: 'rules',
  }
  run('plan', role, 'comprehensive', { interviewDate: '2026-11-02', bank: 'Lazard', weeklyGoal: 20 }, 'Sam Lee', plan)

  // The same plan for another interview date: it no longer applies.
  run('stale plan', role, 'comprehensive', { interviewDate: '2026-11-09', bank: '', weeklyGoal: 50 }, '', plan)

  // Much saved: drills (low, middle and high scores, some helped) on five days, stars, marks; the
  // lists shrink. Every time is within an hour of noon UTC, so local days match in most time zones.
  const heavy = empty()
  const picks = bank.filter((_, i) => i % 7 === 3).slice(0, 60)
  const patterns: PointResult[][] = [
    ['missed', 'missed', 'hit'],
    ['partial', 'missed', 'hit', 'hit'],
    ['hit', 'hit', 'partial'],
    ['missed', 'partial'],
    ['hit', 'hit', 'hit'],
  ]
  heavy.drills = sorted(picks.map((x, i) => [x.id, drill(NOW - (i % 5) * DAY - (i + 1) * 60_000, patterns[i % 5], i % 4 === 0)]))
  heavy.tags = sorted([
    ...picks.slice(0, 12).map((x) => [x.id, 'weak'] as [string, 'weak']),
    ...bank.slice(200, 215).map((x) => [x.id, 'mastered'] as [string, 'mastered']),
  ])
  heavy.starred = sorted(bank.slice(300, 320).map((x) => [x.id, true as const]))
  run('heavy', 'Investment Banking', 'focused', { interviewDate: '2026-12-01', bank: 'Goldman Sachs', weeklyGoal: 10 }, 'Alexandra', heavy)

  out('coach-context.json', { MAX_CONTEXT, cases })
})
