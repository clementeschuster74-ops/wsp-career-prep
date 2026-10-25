import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
import { CHAPTERS, ROLES } from '@/data/curriculum'
import type { DrillRecord, MockInterview, Progress } from '@/data/progress'
import { TOPIC_QUESTIONS } from '@/data/questions'
import { yourList } from '@/data/relevance'
import { readiness, reportCard, type Measure, type TopicGrade } from '@/data/readiness'

// Real outputs of the web's readiness.ts (reportCard, and so topicGrade and measure) for every
// role at both depths, over drill histories built from the bundled bank. Never edit the JSON by
// hand:
//   npx vitest run --config Apple/scripts/goldens/readiness.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

const all = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
const points = (hits: number, partials = 0) =>
  Array.from({ length: 10 }, (_, i) => (i < hits ? 'hit' : i < hits + partials ? 'partial' : 'missed'))
const record = (pts: ReturnType<typeof points> | null, helped = false): DrillRecord => ({
  verdict: 'almost',
  at: 1,
  ...(pts ? { attempts: [{ at: 1, verdict: 'almost', points: pts, ...(helped ? { helped } : {}) }] } : {}),
})
const build = (f: (i: number) => DrillRecord | undefined) =>
  Object.fromEntries(
    all.flatMap((x, i) => {
      const r = f(i)
      return r ? [[x.id, r]] : []
    }),
  ) as Record<string, DrillRecord>

// Every score 0 to 10, partial credit, help (capped at 4), records without attempts and a last
// attempt without points; then a strong history with a few lows and gaps; then everything at 10.
const PATTERNS: Record<string, Record<string, DrillRecord>> = {
  empty: {},
  mixed: build((i) =>
    i % 4 === 0
      ? undefined
      : i % 17 === 0
        ? record(null)
        : i % 19 === 0
          ? record([])
          : record(points((i * 7) % 11, i % 5 === 0 ? 1 : 0), i % 13 === 0),
  ),
  strong: build((i) =>
    i % 7 === 0 ? undefined : record(points(i % 29 === 0 ? 4 : i % 3 === 0 ? 8 : 10, i % 3 === 0 ? 1 : 0)),
  ),
  full: build(() => record(points(10))),
}

const measure = (m: Measure) => ({
  level: m.level,
  levelIndex: m.levelIndex,
  progress: m.progress,
  done: m.done,
  toGoal: m.toGoal,
  goalProgress: m.goalProgress,
  practiced: m.practiced,
  total: m.total,
  coverage: m.coverage,
  strength: m.strength,
})
const numbers = (xs: { number: string }[]) => xs.map((x) => x.number)
const topic = (g: TopicGrade) => ({
  ...measure(g),
  topic: g.topic,
  untested: numbers(g.untested),
  practicedQuestions: numbers(g.practicedQuestions),
  low: numbers(g.low),
  mid: numbers(g.mid),
})

// A finished mock of a kind (behavioral; technical, no single topic; final: advanced or Superday)
// whose answers score `scores`, on the given question numbers (the first, repeated, by default).
const SETUPS = {
  behavioral: { mix: 'behavioral', topics: [], source: 'all', difficulty: 'adaptive', length: 'interview' },
  technical: { mix: 'technical', topics: [], source: 'all', difficulty: 'adaptive', length: 'interview' },
  final: { mix: 'full', topics: [], source: 'all', difficulty: 'advanced', length: 'superday' },
} as const
const mock = (
  kind: keyof typeof SETUPS,
  scores: number[],
  numbers: string[],
  done = true,
  id = `${kind}-${scores.join('')}`,
): MockInterview => ({
  id,
  role: 'Investment Banking',
  setup: { ...SETUPS[kind], topics: [...SETUPS[kind].topics] },
  startedAt: 1,
  updatedAt: 2,
  done,
  target: 'medium',
  rounds: [
    { turns: [], answers: scores.map((score, i) => ({ number: numbers[i % numbers.length], asked: 'Q', score, takeaway: '' })) },
  ],
})

test('readiness goldens', () => {
  const cases = ROLES.flatMap((role) =>
    Object.entries(PATTERNS).map(([pattern, drills]) => {
      const card = reportCard(role, drills)
      return { role, pattern, overall: measure(card.overall), topics: card.topics.map(topic) }
    }),
  )
  // readiness(): the Technical level, the Behavioral milestones and the three mocks to pass, for
  // each role over each drill pattern, with mock sets that pass, fall short or are unfinished.
  const alwaysOf = (role: (typeof ROLES)[number]) => yourList(role).flatMap((t) => t.always).map((x) => x.number)
  const mockSets = (role: (typeof ROLES)[number]) => {
    const always = alwaysOf(role)
    const other = ['ACC-1']
    return {
      none: {},
      // Every answer Almost There or better (so none of the always-asked ones is Shaky)
      passed: Object.fromEntries(
        (['behavioral', 'technical', 'final'] as const).map((k) => [k, mock(k, [8, 9, 10, 7, 9], other)]),
      ),
      // Too short (3 answers); then 75% good but an always-asked answer is Shaky; then unfinished
      short: { a: mock('behavioral', [10, 10, 10], other) },
      shaky: { a: mock('technical', [10, 10, 10, 10, 2], [...other, ...other, ...other, ...other, always[0]]) },
      unfinished: { a: mock('final', [10, 10, 10, 10], other, false) },
    }
  }
  const readinessCases = ROLES.flatMap((role) =>
    Object.entries(PATTERNS).flatMap(([pattern, drills]) =>
      Object.entries(mockSets(role)).map(([mocks, set]) => {
        const r = readiness(role, { drills, mocks: set } as unknown as Progress)
        return {
          role,
          pattern,
          mocks,
          technical: measure(r.technical),
          behavioral: {
            done: r.behavioral.done,
            total: r.behavioral.total,
            milestones: r.behavioral.milestones,
          },
          mockProgress: r.mocks,
          ready: r.ready,
        }
      }),
    ),
  )
  out('readiness.json', {
    patterns: PATTERNS,
    mockSets: Object.fromEntries(ROLES.map((role) => [role, mockSets(role)])),
    cases,
    readinessCases,
  })
})
