import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { format, resolveConfig } from 'prettier'
import { test } from 'vitest'
import { CHAPTERS, CURRICULA } from '@/data/curriculum'
import type { PointResult, Verdict } from '@/data/drill'
import {
  CONCEPTS,
  conceptDrillSet,
  conceptRecords,
  conceptsOf,
  conceptsUnderstood,
  focusAreas,
  questionsFor,
} from '@/data/focus'
import type { Attempt, DrillRecord } from '@/data/progress'
import { TOPIC_QUESTIONS } from '@/data/questions'

// Real outputs of src/data/focus.ts for the native parity test (Apple/Tests/FocusTests.swift):
// the concept table, every concept's questions, and Focus Areas, concept records and concepts
// understood for seeded drill histories over the bundled bank. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/focus.vitest.config.ts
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

const bank = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
const lessons = CHAPTERS.flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons.map((l) => l.id)))
// Takeaways that probe the "why" line: colons, semicolons, trailing punctuation and white space.
const TAKEAWAYS = [
  'Missed the tax shield: depreciation lowers taxes.',
  'Forgot working capital; it ties up cash',
  'Close, but no bridge to equity value,',
  'Good structure.  ',
  'Left out the discount rate. 　',
  'No terminal value..',
  ':starts with a colon',
  '',
  'Ends with a comma, then space ,\t',
]

const scenario = (seed: number) => {
  const r = rng(seed)
  const pick = <T>(xs: readonly T[]) => xs[Math.floor(r() * xs.length)]
  let clock = 1_700_000_000_000 + seed * 10_000_000
  const tick = () => (clock += 1 + Math.floor(r() * 5000))
  // A run of neighbouring questions, so the same concepts come up in several of them.
  const start = Math.floor(r() * (bank.length - 60))
  const pool = bank.slice(start, start + 20 + Math.floor(r() * 40))
  const drills: Record<string, DrillRecord> = {}
  const focus: Record<string, number> = {}
  const sessions: Record<
    string,
    Record<string, { status: 'understood' | 'shaky'; at: number }>
  > = {}
  const missRate = r() * 0.6
  for (let n = 0; n < 15 + Math.floor(r() * 50); n++) {
    const x = pick(pool)
    const tags = conceptsOf(x)
    let points: PointResult[] = tags.map(() => {
      const v = r()
      return v < missRate ? 'missed' : v < missRate * 1.4 ? 'partial' : 'hit'
    })
    if (r() < 0.05) points = points.slice(0, -1)
    const helped = r() < 0.08
    const verdict: Verdict =
      points.every((p) => p === 'hit') && !helped ? 'ready' : r() < 0.5 ? 'almost' : 'needs-work'
    const attempt: Attempt = { at: tick(), verdict, points }
    if (helped) attempt.helped = true
    else if (r() < 0.1) attempt.helped = false
    if (r() < 0.5) attempt.takeaway = pick(TAKEAWAYS)
    const was = drills[x.id]
    drills[x.id] = {
      verdict,
      at: attempt.at,
      attempts: [...(was?.attempts ?? []), attempt].slice(-6),
    }
  }
  for (let n = 0; n < Math.floor(r() * 6); n++) focus[pick(r() < 0.5 ? pool : bank).id] = tick()
  // Added before its drills, a stale focus at 0, and ids that aren't in the bank.
  if (r() < 0.5) {
    const drilled = Object.keys(drills)
    if (drilled.length) focus[pick(drilled)] = clock - 10_000_000
  }
  if (r() < 0.3) focus[pick(pool).id] = 0
  if (r() < 0.3) {
    focus['mine-1'] = tick()
    drills['mine-2'] = {
      verdict: 'almost',
      at: tick(),
      attempts: [{ at: clock, verdict: 'almost', points: ['missed'] }],
    }
  }
  const concepts = [...new Set(pool.flatMap(conceptsOf))]
  // Half the session results are on concepts a drill fell short on, so "learned" comes up.
  const missed = [
    ...new Set(
      pool.flatMap((x) =>
        conceptsOf(x).filter((_, i) => drills[x.id]?.attempts?.some((a) => a.points[i] !== 'hit')),
      ),
    ),
  ]
  for (let n = 0; n < Math.floor(r() * 8); n++) {
    const lesson = pick(lessons)
    sessions[lesson] ??= {}
    sessions[lesson][pick(missed.length && r() < 0.5 ? missed : concepts)] = {
      status: r() < 0.5 ? 'understood' : 'shaky',
      at: tick(),
    }
  }
  return { drills, focus, sessions, concepts }
}

const numbers = (xs: { number: string }[]) => xs.map((x) => x.number)

test('focus goldens', async () => {
  const scenarios = Array.from({ length: 24 }, (_, seed) => {
    const { drills, focus, sessions, concepts } = scenario(seed + 1)
    const areas = focusAreas(drills, focus, sessions)
    const studied = Object.keys(sessions)
    const topicLessons = CHAPTERS.map((c) =>
      CURRICULA[c].flatMap((s) => s.lessons.map((l) => l.id)),
    )
    const untouched = Object.keys(CONCEPTS)
      .filter((id) => !concepts.includes(id))
      .slice(seed, seed + 3)
    const ids = [...concepts, ...untouched]
    return {
      drills,
      focus,
      sessions,
      focusAreas: {
        concepts: areas.concepts.map((c) => ({
          id: c.concept.id,
          shaky: c.shaky,
          learned: c.learned,
          missedIn: numbers(c.missedIn),
          questions: numbers(c.questions),
          drillSet: numbers(conceptDrillSet(c)),
        })),
        questions: areas.questions.map((p) => ({
          number: p.question.number,
          source: p.source,
          at: p.at,
          verdict: p.verdict ?? null,
          why: p.why,
          learn: p.learn,
        })),
      },
      conceptRecords: { ids, records: conceptRecords(ids, drills) },
      understood: [
        ...[...studied, ...lessons.filter((_, i) => i % 7 === seed % 7)].map((l) => ({
          lessons: [l],
          ...conceptsUnderstood(l, drills, sessions),
        })),
        ...topicLessons.map((ls) => ({ lessons: ls, ...conceptsUnderstood(ls, drills, sessions) })),
      ],
    }
  })
  await out('focus.json', {
    concepts: Object.values(CONCEPTS),
    questionsFor: Object.fromEntries(
      Object.keys(CONCEPTS).map((id) => [id, numbers(questionsFor(id)).join(' ')]),
    ),
    scenarios,
  })
}, 300_000)
