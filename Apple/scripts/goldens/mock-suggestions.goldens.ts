import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
import { suggestionsFor, timeOf } from '@/components/mock/suggestions'
import { CHAPTERS, ROLES } from '@/data/curriculum'
import type { PointResult, Verdict } from '@/data/drill'
import { conceptsOf } from '@/data/focus'
import { DEFAULT_SETUP, sourceQuestions, type Length, type MockSetup, type Source } from '@/data/mock'
import type { DrillRecord } from '@/data/progress'
import { TOPIC_QUESTIONS } from '@/data/questions'

// Real outputs of src/components/mock/suggestions.ts for the native parity test
// (Apple/Tests/MockSuggestionsTests.swift): how long setups run, and every role's suggestions for
// an empty record, seeded drill histories over the bundled bank (counts from the web's own
// sourceQuestions, as MockHome passes them) and edge counts (lists over 8 and over 40, one
// question, nothing to work on). Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/mock-suggestions.vitest.config.ts

// mulberry32, so the cases are the same on every run.
const rng = (seed: number) => () => {
  seed = (seed + 0x6d2b79f5) | 0
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed)
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296
}

const bank = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
const SOURCES: Source[] = ['all', 'needs-work', 'starred', 'not-tried']

// The student's drills and stars: none, then seeded histories over the bank, some mostly missed.
const lists = (seed: number) => {
  const drills: Record<string, DrillRecord> = {}
  const starred: Record<string, true> = {}
  if (seed === 0) return { drills, starred }
  const r = rng(seed)
  const pick = <T>(xs: readonly T[]) => xs[Math.floor(r() * xs.length)]
  let clock = 1_700_000_000_000 + seed * 10_000_000
  const missRate = 0.1 + r() * 0.8
  for (let n = 0; n < 20 + Math.floor(r() * 400); n++) {
    const x = pick(bank)
    let points: PointResult[] = conceptsOf(x).map(() => {
      const v = r()
      return v < missRate ? 'missed' : v < missRate * 1.4 ? 'partial' : 'hit'
    })
    if (r() < 0.05) points = []
    const verdict: Verdict = points.every((p) => p === 'hit') ? 'ready' : 'almost'
    const at = (clock += 1 + Math.floor(r() * 5000))
    const was = drills[x.id]
    drills[x.id] = { verdict, at, attempts: [...(was?.attempts ?? []), { at, verdict, points }].slice(-6) }
  }
  for (let n = 0; n < Math.floor(r() * 60); n++) starred[pick(bank).id] = true
  return { drills, starred }
}
const LISTS = [0, 1, 2, 3, 4, 5, 6, 7].map(lists)

const EDGE_COUNTS: Record<Source, number>[] = [
  { all: 0, 'needs-work': 0, starred: 0, 'not-tried': 0 },
  { all: 100, 'needs-work': 1, starred: 1, 'not-tried': 1 },
  { all: 100, 'needs-work': 8, starred: 40, 'not-tried': 8 },
  { all: 100, 'needs-work': 9, starred: 41, 'not-tried': 9 },
  { all: 100, 'needs-work': 0, starred: 0, 'not-tried': 3 },
  { all: 100, 'needs-work': 0, starred: 2, 'not-tried': 57 },
]

test('mock suggestions goldens', () => {
  const LENGTHS: Length[] = ['quick', 'interview', 'superday']
  const times = LENGTHS.flatMap((length) =>
    [undefined, 0, 1, 2, 3, 4, 5, 6, 7, 8, 11, 13, 40].map((count) => {
      const setup: MockSetup = { ...DEFAULT_SETUP, length, ...(count === undefined ? {} : { count }) }
      return { setup, time: timeOf(setup) }
    }),
  )

  const cases: unknown[] = []
  for (const role of ROLES)
    LISTS.forEach((l, list) => {
      const counts = Object.fromEntries(
        SOURCES.map((s) => [s, sourceQuestions(s, role, l).length]),
      ) as Record<Source, number>
      for (const c of [counts, ...EDGE_COUNTS])
        cases.push({ role, list, counts: c, suggestions: suggestionsFor(role, (s) => c[s], l.drills) })
    })

  writeFileSync(
    fileURLToPath(new URL('mock-suggestions.json', import.meta.url)),
    JSON.stringify({ roles: ROLES, lists: LISTS, times, cases }) + '\n',
  )
}, 300_000)
