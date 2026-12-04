import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test, vi } from 'vitest'
import { CHAPTERS, ROLES } from '@/data/curriculum'
import type { PointResult, Verdict } from '@/data/drill'
import { conceptsOf } from '@/data/focus'
import {
  FORMATS,
  answerSeconds,
  average,
  interviewPool,
  lengthLabel,
  nextTarget,
  outOf,
  pickNext,
  roundOpening,
  setupLine,
  setupSentence,
  shapeOf,
  sourceQuestions,
  startTarget,
  type Difficulty,
  type Format,
  type Length,
  type Mix,
  type MockSetup,
  type Source,
  type Target,
} from '@/data/mock'
import { nextQuestion } from '@/data/mockRun'
import type { DrillRecord, MockInterview } from '@/data/progress'
import { TOPIC_QUESTIONS } from '@/data/questions'

// Real outputs of src/data/mock.ts for the native parity test (Apple/Tests/MockTests.swift): the
// setup's words, every source's questions, interview pools, weighted picks with a seeded random,
// the next question of seeded interviews, adaptive difficulty and score formatting, over the
// bundled bank and every role. Questions are written as their index in the bank (every topic's
// questions in topic order). Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/mock.vitest.config.ts

// mulberry32, so the cases are the same on every run.
const rng = (seed: number) => () => {
  seed = (seed + 0x6d2b79f5) | 0
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed)
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296
}

const bank = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
const index = new Map(bank.map((x, i) => [x.id, i]))
const ix = (xs: { id: string }[]) => xs.map((x) => index.get(x.id)!).join(' ')

const MIXES: Mix[] = ['full', 'technical', 'behavioral']
const SOURCES: Source[] = ['all', 'needs-work', 'starred', 'not-tried']
const DIFFICULTIES: Difficulty[] = ['standard', 'advanced', 'adaptive']
const LENGTHS: Length[] = ['quick', 'interview', 'superday']
const TARGETS: Target[] = ['easy', 'medium', 'hard']

// The student's drills and stars: none, then seeded histories over the bank.
const lists = (seed: number) => {
  const drills: Record<string, DrillRecord> = {}
  const starred: Record<string, true> = {}
  if (seed === 0) return { drills, starred }
  const r = rng(seed)
  const pick = <T>(xs: readonly T[]) => xs[Math.floor(r() * xs.length)]
  let clock = 1_700_000_000_000 + seed * 10_000_000
  const missRate = r() * 0.6
  for (let n = 0; n < 30 + Math.floor(r() * 150); n++) {
    const x = pick(bank)
    let points: PointResult[] = conceptsOf(x).map(() => {
      const v = r()
      return v < missRate ? 'missed' : v < missRate * 1.4 ? 'partial' : 'hit'
    })
    if (r() < 0.05) points = []
    const verdict: Verdict = points.every((p) => p === 'hit') ? 'ready' : 'almost'
    const at = (clock += 1 + Math.floor(r() * 5000))
    const was = drills[x.id]
    const asked = r() < 0.5 ? [x.q] : undefined
    drills[x.id] = {
      verdict,
      at,
      ...(asked ? { asked } : {}),
      attempts: [...(was?.attempts ?? []), { at, verdict, points }].slice(-6),
    }
  }
  for (let n = 0; n < Math.floor(r() * 40); n++) starred[pick(bank).id] = true
  return { drills, starred }
}
const LISTS = [0, 1, 2, 3].map(lists)

const TOPIC_SETS: string[][] = [
  [],
  ['Brainteasers'],
  ['Accounting', 'Behavioral / Practical Judgment'],
  ['LBO / Sponsors', 'M&A'],
]

test('mock goldens', () => {
  // The setup in words, and its shape.
  const words: unknown[] = []
  let n = 0
  for (const mix of MIXES)
    for (const source of SOURCES)
      for (const difficulty of DIFFICULTIES)
        for (const length of LENGTHS)
          for (const topics of TOPIC_SETS)
            for (const extra of [{}, { count: 1 }, { count: 23, whole: true }]) {
              const setup = { mix, topics, source, difficulty, length, ...extra } as MockSetup
              const role = ROLES[n++ % ROLES.length]
              words.push({
                setup,
                role,
                line: setupLine(setup),
                sentence: setupSentence(setup, role),
                length: lengthLabel(setup),
                shape: shapeOf(setup),
              })
            }
  // The formats (a Coffee chat, a Resume story) name themselves and have their own script, opening
  // and answer clock.
  const formats: Format[] = ['coffee-chat', 'resume-story']
  for (const format of formats)
    for (const role of ROLES) {
      const setup = { mix: 'behavioral', topics: [], source: 'all', difficulty: 'standard', length: 'quick', format } as MockSetup
      words.push({
        setup,
        role,
        line: setupLine(setup),
        sentence: setupSentence(setup, role),
        length: lengthLabel(setup),
        shape: shapeOf(setup),
        seconds: answerSeconds(setup),
      })
    }

  // Every source's questions, for every role and list, on every topic and on some.
  const sources: unknown[] = []
  for (const role of ROLES)
    for (const source of SOURCES)
      LISTS.forEach((l, list) => {
        for (const topics of [undefined, ['Accounting', 'Behavioral / Practical Judgment']])
          sources.push({
            role,
            source,
            list,
            topics,
            questions: ix(sourceQuestions(source, role, l, topics)),
          })
      })

  // Interview pools, and weighted picks from them with a seeded random.
  const pools: unknown[] = []
  const picks: unknown[] = []
  let seed = 1
  for (const role of ROLES)
    for (const mix of MIXES)
      for (const source of SOURCES)
        for (const shape of [
          { length: 'interview' },
          { length: 'superday' },
          { length: 'quick', count: 40 },
        ])
          for (const topics of [[], ['Brainteasers']]) {
            const list = seed % LISTS.length
            const setup = { mix, topics, source, difficulty: 'adaptive', ...shape } as MockSetup
            const { pool, toppedUp, own } = interviewPool(setup, role, LISTS[list])
            pools.push({ role, setup, list, pool: ix(pool), toppedUp, own: ix(own) })
            for (let k = 0; k < 3; k++) {
              const r = rng(seed++)
              const used = pool.filter(() => r() < 0.3).map((x) => x.id)
              const target = TARGETS[Math.floor(r() * 3)]
              const perRound = shapeOf(setup).perRound
              const slot = Math.floor(r() * (perRound + 1))
              const preferred = toppedUp && r() < 0.8 ? own.map((x) => x.id) : undefined
              const randomSeed = seed++
              const x = pickNext({
                pool,
                used: new Set(used),
                role,
                target,
                mix,
                slot,
                perRound,
                preferred: preferred && new Set(preferred),
                random: rng(randomSeed),
              })
              picks.push({
                role,
                pool: pools.length - 1,
                used: ix(used.map((id) => ({ id }))),
                target,
                mix,
                slot,
                perRound,
                preferred: preferred && ix(preferred.map((id) => ({ id }))),
                seed: randomSeed,
                picked: x ? index.get(x.id)! : null,
              })
            }
          }

  // The next question of seeded interviews part way through, with Math.random seeded.
  const interviews: unknown[] = []
  for (let k = 0; k < 160; k++) {
    const r = rng(10_000 + k)
    const role = ROLES[k % ROLES.length]
    const setup: MockSetup = {
      mix: MIXES[Math.floor(r() * 3)],
      topics: r() < 0.5 ? [] : TOPIC_SETS[1 + Math.floor(r() * 3)],
      source: SOURCES[Math.floor(r() * 4)],
      difficulty: DIFFICULTIES[Math.floor(r() * 3)],
      length: LENGTHS[Math.floor(r() * 3)],
      ...(r() < 0.25 ? { count: 1 + Math.floor(r() * 40) } : {}),
    }
    const list = k % LISTS.length
    const { pool } = interviewPool(setup, role, LISTS[list])
    const { rounds, perRound } = shapeOf(setup)
    const roundCount = 1 + Math.floor(r() * rounds)
    const m: MockInterview = {
      id: `golden-${k}`,
      role,
      setup,
      startedAt: 1_700_000_000_000,
      updatedAt: 1_700_000_000_000,
      done: false,
      target: TARGETS[Math.floor(r() * 3)],
      rounds: Array.from({ length: roundCount }, (_, i) => {
        const answered = i < roundCount - 1 ? perRound : Math.floor(r() * (perRound + 2))
        return {
          turns: [{ from: 'coach' as const, text: roundOpening({ setup }, i) }],
          answers: Array.from({ length: answered }, () => {
            const x = pool[Math.floor(r() * pool.length)] ?? bank[0]
            return { number: x.number, asked: x.q, score: Math.floor(r() * 11), takeaway: '' }
          }),
        }
      }),
    }
    if (r() < 0.5) {
      const x = pool[Math.floor(r() * pool.length)] ?? bank[0]
      m.current = { number: x.number, asked: x.q, followUp: false }
    }
    const randomSeed = 20_000 + k
    const spy = vi.spyOn(Math, 'random').mockImplementation(rng(randomSeed))
    const next = nextQuestion(m, role, LISTS[list])
    spy.mockRestore()
    interviews.push({
      mock: m,
      list,
      seed: randomSeed,
      opening: m.rounds.map((_, i) => roundOpening(m, i)),
      next: next ? index.get(next.question.id)! : null,
    })
  }

  // A format asks its script in order (no pool, no random), after however many it has asked.
  for (const format of formats)
    for (let asked = 0; asked <= FORMATS[format].script.length; asked++) {
      const role = ROLES[asked % ROLES.length]
      const setup: MockSetup = { mix: 'behavioral', topics: [], source: 'all', difficulty: 'standard', length: 'quick', format }
      const m: MockInterview = {
        id: `golden-${format}-${asked}`,
        role,
        setup,
        startedAt: 1_700_000_000_000,
        updatedAt: 1_700_000_000_000,
        done: false,
        target: 'medium',
        rounds: [
          {
            turns: [{ from: 'coach', text: roundOpening({ setup }, 0) }],
            answers: FORMATS[format].script.slice(0, asked).map((number) => ({ number, asked: 'Q', score: 8, takeaway: '' })),
          },
        ],
      }
      const next = nextQuestion(m, role, LISTS[0])
      interviews.push({
        mock: m,
        list: 0,
        seed: 0,
        opening: [roundOpening(m, 0)],
        next: next ? index.get(next.question.id)! : null,
      })
    }

  const targets = DIFFICULTIES.flatMap((d) =>
    TARGETS.flatMap((current) =>
      [0, 1, 3, 4, 4.5, 5, 6, 7, 7.9, 8, 9, 10].map((score) => ({
        difficulty: d,
        current,
        score,
        next: nextTarget(d, current, score),
      })),
    ),
  )

  const scoreLists = [
    [],
    [7],
    [7, 8],
    [6, 7, 7],
    [10, 9, 8, 0],
    [1, 2],
    [3.3, 4.4],
    [6, 7, 8, 9, 8, 8],
    [0.05, 0.1],
  ]
  const scores = [
    ...scoreLists.map((s) => ({ scores: s, average: average(s), text: outOf(average(s)) })),
    ...[0, 0.25, 0.75, 1.05, 1.15, 2.45, 6.5, 7.25, 9.95, 10, 8.333333].map((s) => ({
      score: s,
      text: outOf(s),
    })),
  ]

  writeFileSync(
    fileURLToPath(new URL('mock.json', import.meta.url)),
    JSON.stringify({
      bank: bank.map((x) => x.number).join(' '),
      roles: ROLES,
      lists: LISTS,
      startTargets: Object.fromEntries(DIFFICULTIES.map((d) => [d, startTarget(d)])),
      words,
      sources,
      pools,
      picks,
      interviews,
      targets,
      scores,
    }) + '\n',
  )
}, 300_000)
