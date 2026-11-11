import { dayKey, mockFinished, practiceDays, streaks } from './activity'
import { mockKindOf } from './behavioral'
import { ROLES, technicalChaptersFor, type Chapter, type Role } from './curriculum'
import { outOf10 } from './drill'
import type { Progress } from './progress'
import { bandOf } from './questionMeta'
import { readiness } from './readiness'
import { yourList } from './relevance'

// Achievements (badges): milestones worked out from what the app already saves. Each check is a
// pure function of progress and the role; a badge is recorded the first time its check passes
// (progress.badges, by the caller: newlyEarned, then progress.awardBadges) and never taken back.
// Badges reward habits and progress; they never feed readiness.

export type BadgeKind =
  'first' | 'level' | 'category' | 'nailed' | 'learning' | 'streak' | 'mock' | 'game'
export type Badge = {
  id: string
  name: string
  // How it's earned, in a line.
  detail: string
  kind: BadgeKind
  // Whether it's earned now, and where they stand toward a count badge.
  check: (c: Ctx) => { earned: boolean; have?: number; need?: number }
}
// What a check reads, worked out once for all the badges: the progress, the student's role's
// readiness, and the days with practice.
type Ctx = {
  progress: Progress
  now: number
  ready: ReturnType<typeof readiness>
  days: ReadonlySet<string>
}

// Every scored attempt, oldest first per question, with its score out of 10.
const attempts = (p: Progress) =>
  Object.entries(p.drills).map(([id, r]) => ({
    id,
    scores: (r.attempts ?? [])
      .filter((a) => a.points.length)
      .map((a) => outOf10(a.points, a.helped, a.delivery, a.hinted)),
  }))

// How many concepts the student last showed they understand in a study session's quick check,
// across sessions.
function understoodConcepts(p: Progress) {
  const latest: Record<string, { status: string; at: number }> = {}
  for (const s of Object.values(p.sessions))
    for (const [id, v] of Object.entries(s)) if (!latest[id] || v.at > latest[id].at) latest[id] = v
  return Object.values(latest).filter((v) => v.status === 'understood').length
}

const count = (have: number, need: number) => ({
  earned: have >= need,
  have: Math.min(have, need),
  need,
})

const ROLE_SHORT: Record<Role, string> = {
  'Investment Banking': 'IB',
  'Private Equity': 'PE',
  Restructuring: 'RX',
  'Hedge Fund / Equity Research': 'HF / ER',
  'Corporate FP&A': 'FP&A',
  'Sales & Trading': 'S&T',
}
const slug = (s: string) =>
  s
    .toLowerCase()
    .replace(/[^a-z]+/g, '-')
    .replace(/^-|-$/g, '')

// A category's name on its achievement: short enough to read at a glance.
const CATEGORY_NAME: Record<Chapter, string> = {
  Accounting: 'Accounting',
  'EV / Equity Value / Capital Structure': 'EV',
  Valuation: 'Valuation',
  'M&A': 'M&A',
  'LBO / Sponsors': 'LBO',
  'Financial Modeling / Excel Logic': 'Modeling',
  'Corporate Finance / Markets': 'Corp Fin',
  Brainteasers: 'Brainteasers',
  'Industry / Deal Judgment': 'Industry',
  'Behavioral / Practical Judgment': 'Behavioral',
}
// Only categories that matter for a role count: 15 or more always- or usually-asked questions
// (the rule for a category's mock interview).
const MIN_CATEGORY = 15

// The badges for a role in the order shown: the fixed ones, three readiness badges (Technical
// halfway, Technical ready, ready for the role), a Ready badge for each category on its list, then
// the counts, streaks, mocks and games. Readiness and category badges earned under another role
// stay listed (the student changed role): badges are kept once earned.
export function badgesFor(role: Role, progress?: Progress): Badge[] {
  const kept = (b: Badge) => !!progress?.badges[b.id]
  // A badge for a role or category that isn't the current one is listed only once earned.
  const listed = (b: Badge, current: boolean): Badge[] =>
    current ? [b] : kept(b) ? [{ ...b, check: () => ({ earned: true }) }] : []
  const fixed: Badge[] = [
    {
      id: 'first-drill',
      name: 'First Drill',
      detail: 'Drill your first question.',
      kind: 'first',
      check: ({ progress }) => ({ earned: attempts(progress).some((a) => a.scores.length > 0) }),
    },
    {
      id: 'first-nailed',
      name: 'First Nailed It',
      detail: 'Nail a question: every key point, well built.',
      kind: 'first',
      check: ({ progress }) => ({ earned: attempts(progress).some((a) => a.scores.includes(10)) }),
    },
    {
      id: 'first-study',
      name: 'First Study Session',
      detail: 'Work through a concept in a study session.',
      kind: 'first',
      check: ({ progress }) => ({
        earned: Object.values(progress.sessions).some((s) => Object.keys(s).length > 0),
      }),
    },
    {
      id: 'first-mock',
      name: 'First Mock Interview',
      detail: 'Finish a mock interview.',
      kind: 'first',
      check: ({ progress }) => ({ earned: Object.values(progress.mocks).some(mockFinished) }),
    },
  ]
  const levels: Badge[] = ROLES.flatMap((r) => {
    const short = ROLE_SHORT[r]
    const id = slug(short)
    return [
      {
        id: `technical-half-${id}`,
        name: `${short} Technical 50%`,
        detail: `Get halfway to Managing Director in Technical for ${r}.`,
        kind: 'level' as const,
        check: ({ ready }: Ctx) => ({ earned: ready.technical.goalProgress >= 0.5 }),
      },
      {
        id: `technical-ready-${id}`,
        name: `${short} Technical Ready`,
        detail: `Reach Managing Director in Technical for ${r}.`,
        kind: 'level' as const,
        check: ({ ready }: Ctx) => ({ earned: ready.technical.done }),
      },
      {
        id: `ready-${id}`,
        name: `Ready for ${short}`,
        detail: `Be ready for ${r}: Technical at Managing Director and every Behavioral milestone done.`,
        kind: 'level' as const,
        check: ({ ready }: Ctx) => ({ earned: ready.ready }),
      },
    ].flatMap((b) => listed(b, r === role))
  })
  // Behavioral is measured by its milestones, not by Technical, so it has no category badge.
  const onList = new Map(yourList(role).map((t) => [t.topic, t.always.length + t.usually.length]))
  const categories: Badge[] = technicalChaptersFor(role).flatMap((c) =>
    listed(
      {
        id: `category-${slug(c)}`,
        name: `${CATEGORY_NAME[c]} Ready`,
        detail: `Reach Managing Director on ${c}.`,
        kind: 'category',
        check: ({ ready }) => ({
          earned: ready.card.topics.some((t) => t.topic === c && t.done),
        }),
      },
      (onList.get(c) ?? 0) >= MIN_CATEGORY,
    ),
  )
  const rest: Badge[] = [
    ...[10, 50, 150].map((n) => ({
      id: `nailed-${n}`,
      name: `Nailed ${n}`,
      detail: `Nail ${n} different questions.`,
      kind: 'nailed' as const,
      check: ({ progress }: Ctx) =>
        count(attempts(progress).filter((a) => a.scores.includes(10)).length, n),
    })),
    {
      id: 'comeback',
      name: 'Shaky to Nailed',
      detail: 'Nail a question you were Shaky on before.',
      kind: 'nailed',
      check: ({ progress }) => ({
        earned: attempts(progress).some((a) => {
          const shaky = a.scores.findIndex((s) => bandOf(s) === 'shaky')
          return shaky >= 0 && a.scores.slice(shaky + 1).includes(10)
        }),
      }),
    },
    {
      id: 'concepts-10',
      name: '10 Concepts Learned',
      detail: 'Show you understand 10 concepts in study sessions.',
      kind: 'learning',
      check: ({ progress }) => count(understoodConcepts(progress), 10),
    },
    ...[3, 7, 14].map((n) => ({
      id: `streak-${n}`,
      name: `${n}-Day Streak`,
      detail: `Drill, study, interview or play ${n} days in a row.`,
      kind: 'streak' as const,
      check: ({ days, now }: Ctx) => count(streaks(days, now).longest, n),
    })),
    {
      id: 'superday',
      name: 'Superday Survivor',
      detail: 'Finish a Superday mock interview.',
      kind: 'mock',
      // The final-round mock: the Superday for Investment Banking, the Advanced Interview elsewhere
      check: ({ progress }) => ({
        earned: Object.values(progress.mocks).some(
          (m) => mockFinished(m) && mockKindOf(m) === 'final',
        ),
      }),
    },
    {
      id: 'flawless-mock',
      name: 'Flawless Mock',
      detail: 'Nail every answer in a mock interview of 4 or more questions.',
      kind: 'mock',
      check: ({ progress }) => ({
        earned: Object.values(progress.mocks).some((m) => {
          const answers = m.rounds.flatMap((r) => r.answers)
          return m.done && answers.length >= 4 && answers.every((a) => a.score === 10)
        }),
      }),
    },
    // The daily games
    {
      id: 'first-game',
      name: 'First Brain Teaser',
      detail: 'Finish a daily brain teaser.',
      kind: 'game',
      check: ({ progress }) => ({ earned: Object.keys(progress.games).length > 0 }),
    },
    {
      id: 'perfect-puzzle',
      name: 'Perfect Puzzle',
      detail: 'Solve a daily brain teaser with no mistakes.',
      kind: 'game',
      check: ({ progress }) => ({
        earned: Object.values(progress.games).some((g) => g.solved && g.mistakes === 0),
      }),
    },
    {
      id: 'daily-puzzler',
      name: '7-Day Puzzler',
      detail: 'Play a daily brain teaser 7 days in a row.',
      kind: 'game',
      // The days played, as the Home streak counts them (not the puzzles' own dates).
      check: ({ progress, now }) =>
        count(
          streaks(new Set(Object.values(progress.games).map((g) => dayKey(g.at))), now, false)
            .longest,
          7,
        ),
    },
    {
      id: 'games-25',
      name: '25 Brain Teasers',
      detail: 'Finish 25 daily brain teasers.',
      kind: 'game',
      check: ({ progress }) => count(Object.keys(progress.games).length, 25),
    },
  ]
  return [...fixed, ...levels, ...categories, ...rest]
}

// Each badge for the role, in order, with whether it's earned (checked now, or recorded earlier:
// an earned badge stays earned), when it was recorded, and progress toward a count badge.
export function badgeStatus(progress: Progress, role: Role, now = Date.now()) {
  const ctx: Ctx = {
    progress,
    now,
    ready: readiness(role, progress),
    days: practiceDays(progress),
  }
  return badgesFor(role, progress).map((b) => {
    const c = b.check(ctx)
    const at = progress.badges[b.id]?.at
    return { ...b, ...c, earned: c.earned || at !== undefined, at }
  })
}

// The ids of badges whose check passes now but aren't recorded yet: record them with
// progress.awardBadges. An existing student's first open earns everything already behind them.
export const newlyEarned = (progress: Progress, role: Role, now = Date.now()) =>
  badgeStatus(progress, role, now)
    .filter((b) => b.earned && b.at === undefined)
    .map((b) => b.id)
