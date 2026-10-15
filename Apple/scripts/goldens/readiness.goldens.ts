import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
import { CHAPTERS, ROLES } from '@/data/curriculum'
import type { DrillRecord } from '@/data/progress'
import { TOPIC_QUESTIONS } from '@/data/questions'
import { reportCard, type Measure, type TopicGrade } from '@/data/readiness'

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
  graded: g.graded,
  extra: g.extra,
  extraPracticed: g.extraPracticed,
  untested: numbers(g.untested),
  practicedQuestions: numbers(g.practicedQuestions),
  low: numbers(g.low),
  mid: numbers(g.mid),
  extraUntested: numbers(g.extraUntested),
})

test('readiness goldens', () => {
  const cases = ROLES.flatMap((role) =>
    (['focused', 'comprehensive'] as const).flatMap((depth) =>
      Object.entries(PATTERNS).map(([pattern, drills]) => {
        const card = reportCard(role, depth, drills)
        return { role, depth, pattern, overall: measure(card.overall), topics: card.topics.map(topic) }
      }),
    ),
  )
  out('readiness.json', { patterns: PATTERNS, cases })
})
