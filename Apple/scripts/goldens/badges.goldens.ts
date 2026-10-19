import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
import { badgeStatus, newlyEarned } from '@/data/badges'
import { CHAPTERS, CURRICULA } from '@/data/curriculum'
import type { Delivery, PointResult } from '@/data/drill'
import type { DrillRecord, MockInterview, Progress } from '@/data/progress'
import { TOPIC_QUESTIONS } from '@/data/questions'
import { yourListFlat } from '@/data/relevance'
import { milestones } from '@/data/behavioral'
import { syllabusFor } from '@/data/syllabus'

// Real outputs of the web's badges.ts (badgeStatus: every badge for the role, in order, with whether
// it's earned, when it was recorded and progress toward a count; and newlyEarned) for Investment
// Banking and Private Equity over progress states that reach each rule: a first drill, a comeback,
// nailed counts, study concepts, a flawless Superday, daily games, streaks, a ready student, and
// badges kept from another role. Each case carries the progress and time it was built from, so the
// Swift test reads the same input. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/badges.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

// Thursday 2026-10-15, midday UTC; every time is a whole day from it, so local days match in any
// time zone within 11 hours of UTC.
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
  badges: {},
  games: {},
})
const bank = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
const NAILED: PointResult[] = ['hit', 'hit']
const SHAKY: PointResult[] = ['missed', 'missed', 'hit']
const HALF: PointResult[] = ['hit', 'missed']
const attempt = (days: number, points: PointResult[], extra: { helped?: boolean; delivery?: Delivery } = {}) => ({
  at: NOW - days * DAY,
  verdict: 'almost' as const,
  points,
  ...extra,
})
const drill = (...attempts: ReturnType<typeof attempt>[]): DrillRecord => ({
  verdict: 'almost',
  at: attempts[attempts.length - 1].at,
  asked: [],
  attempts,
})
const drills = (list: [string, DrillRecord][]) => Object.fromEntries(list)
const day = (days: number) => new Date(NOW - days * DAY).toISOString().slice(0, 10)

const mock = (id: string, setup: MockInterview['setup'], scores: number[], done = true): MockInterview => ({
  id,
  role: 'Investment Banking',
  setup,
  startedAt: NOW - 5 * DAY,
  updatedAt: NOW - 4 * DAY,
  done,
  target: 'medium',
  rounds: [{ turns: [], answers: scores.map((score) => ({ number: 'ACC-1', asked: 'Q', score, takeaway: '' })) }],
})
const SETUP = { topics: [], source: 'all', difficulty: 'adaptive', length: 'interview' }

const lessons = CHAPTERS.flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons)).filter(
  (l) => syllabusFor(l.id).length >= 6,
)

const states: [string, Progress][] = []
states.push(['empty', empty()])
states.push(['first drill', { ...empty(), drills: drills([[bank[0].id, drill(attempt(1, HALF))]]) }])
// A comeback (Shaky, then Nailed It), a Nailed It with help (capped), one with a delivery fail (9).
states.push([
  'comeback and caps',
  {
    ...empty(),
    drills: drills([
      [bank[0].id, drill(attempt(3, SHAKY), attempt(2, NAILED))],
      [bank[1].id, drill(attempt(1, NAILED, { helped: true }))],
      [bank[2].id, drill(attempt(1, NAILED, { delivery: 'fail' }))],
      [bank[3].id, drill(attempt(1, NAILED, { delivery: 'pass' }))],
    ]),
  },
])
states.push([
  'nailed 12',
  { ...empty(), drills: drills(bank.slice(0, 12).map((x, i) => [x.id, drill(attempt(i % 3, NAILED))])) },
])
states.push([
  'nailed 60',
  { ...empty(), drills: drills(bank.slice(0, 60).map((x, i) => [x.id, drill(attempt(i % 3, NAILED))])) },
])
// Ten concepts understood across two sessions, one understood and later shaky in another session.
{
  const [a, b] = lessons
  const ids = [...syllabusFor(a.id), ...syllabusFor(b.id)].map((i) => i.id)
  const sessions: Progress['sessions'] = {
    [a.id]: Object.fromEntries(syllabusFor(a.id).slice(0, 6).map((i) => [i.id, { status: 'understood' as const, at: NOW - 3 * DAY }])),
    [b.id]: Object.fromEntries(syllabusFor(b.id).slice(0, 5).map((i) => [i.id, { status: 'understood' as const, at: NOW - 2 * DAY }])),
  }
  // The same concept shaky in a later check: it no longer counts.
  const shared = ids.find((id, i) => ids.indexOf(id) !== i)
  if (shared) sessions[b.id][shared] = { status: 'shaky', at: NOW - DAY }
  states.push(['study 10', { ...empty(), sessions }])
  states.push(['study 1', { ...empty(), sessions: { [a.id]: { [syllabusFor(a.id)[0].id]: { status: 'shaky', at: NOW - DAY } } } }])
}
states.push([
  'flawless superday',
  {
    ...empty(),
    mocks: {
      s: mock('s', { ...SETUP, mix: 'full', difficulty: 'advanced', length: 'superday' }, [10, 10, 10, 10]),
      short: mock('short', { ...SETUP, mix: 'technical' }, [10, 10, 10]),
    },
  },
])
states.push([
  'unfinished and near-flawless mocks',
  {
    ...empty(),
    mocks: {
      a: mock('a', { ...SETUP, mix: 'full', difficulty: 'advanced', length: 'superday' }, [10, 10, 10, 10], false),
      b: mock('b', { ...SETUP, mix: 'technical' }, [10, 10, 10, 9]),
    },
  },
])
const games = (days: number[], solved = true, mistakes = 0): Progress['games'] =>
  Object.fromEntries(days.map((k) => [`group-it:${day(k)}`, { at: NOW - k * DAY, solved, mistakes }]))
states.push(['one game, a mistake', { ...empty(), games: games([1], true, 2) }])
states.push(['perfect game', { ...empty(), games: games([2]) }])
states.push(['7 game days', { ...empty(), games: games([1, 2, 3, 4, 5, 6, 7]) }])
states.push(['6 game days and a gap', { ...empty(), games: games([1, 2, 3, 4, 5, 6, 8, 9]) }])
states.push(['25 games', { ...empty(), games: games(Array.from({ length: 25 }, (_, i) => i + 1)) }])
// A streak of 8 days, a gap, then 4 more; the longest counts.
states.push([
  'streaks',
  {
    ...empty(),
    drills: drills(
      [0, 1, 2, 3, 4, 5, 6, 7, 9, 10, 11, 12].map((k, i) => [bank[i].id, drill(attempt(k, HALF))] as [string, DrillRecord]),
    ),
  },
])
states.push([
  'streak 14',
  {
    ...empty(),
    drills: drills(Array.from({ length: 14 }, (_, k) => [bank[k].id, drill(attempt(k, HALF))] as [string, DrillRecord])),
  },
])
// Ready for Investment Banking: its whole list at Nailed It, every milestone question nailed, the
// three mocks passed. For another role the same progress is partial.
{
  const ib = yourListFlat('Investment Banking')
  const p = empty()
  p.drills = drills(ib.map((x) => [x.id, drill(attempt(2, NAILED))] as [string, DrillRecord]))
  for (const m of milestones('Investment Banking', p)) {
    if (m.number) {
      const x = bank.find((q) => q.number === m.number)!
      p.drills[x.id] = drill(attempt(2, NAILED))
    }
  }
  p.mocks = {
    b: mock('b', { ...SETUP, mix: 'behavioral' }, [10, 9, 10, 9, 10]),
    t: mock('t', { ...SETUP, mix: 'technical' }, [10, 9, 10, 9, 10]),
    f: mock('f', { ...SETUP, mix: 'full', difficulty: 'advanced', length: 'superday' }, [10, 9, 10, 9, 10]),
  }
  states.push(['ready IB', p])
  // Technical halfway only: half the list drilled at 10 (about half the way to the goal).
  const half = empty()
  half.drills = drills(ib.slice(0, Math.ceil(ib.length / 2)).map((x) => [x.id, drill(attempt(2, NAILED))] as [string, DrillRecord]))
  states.push(['half IB list', half])
}
// Badges recorded earlier, under other roles and categories, stay listed once earned.
states.push([
  'kept',
  {
    ...empty(),
    badges: {
      'ready-pe': { at: 5 },
      'technical-half-rx': { at: 6 },
      'category-lbo-sponsors': { at: 7 },
      'first-drill': { at: 8 },
      'not-a-badge': { at: 9 },
    },
  },
])

test('badges goldens', () => {
  const cases = states.flatMap(([state, progress]) =>
    ['Investment Banking', 'Private Equity'].map((role) => ({
      state,
      role,
      now: NOW,
      progress,
      statuses: badgeStatus(progress, role as never, NOW).map((b) => ({
        id: b.id,
        name: b.name,
        detail: b.detail,
        kind: b.kind,
        earned: b.earned,
        have: b.have,
        need: b.need,
        at: b.at,
      })),
      newlyEarned: newlyEarned(progress, role as never, NOW),
    })),
  )
  out('badges.json', { cases })
})
