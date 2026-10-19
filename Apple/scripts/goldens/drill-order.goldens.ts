import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test, vi } from 'vitest'
import { CHAPTERS, CURRICULA, ROLES, chaptersFor, type Chapter } from '@/data/curriculum'
import {
  DRILLS_URL,
  SET_TIERS,
  drillHistory,
  drillQuestions,
  drillSetQuestions,
  drillSetUrl,
  extraQuestions,
  orderedTopics,
  rareTopics,
  redoQuestions,
  redoStartUrl,
  setName,
  setQuestions,
  setStartUrl,
  tierStart,
  topicWeight,
  upNext,
} from '@/data/drillOrder'
import type { DrillRecord } from '@/data/progress'
import { TOPIC_QUESTIONS } from '@/data/questions'
import { drillSetParam, parseDrillSet, placeLabel, questionsUrl, type DrillSet, type QuestionView } from '@/lib/routes'
import { runFor, runKey, runSummary, startRun } from '@/lib/run'

// Real outputs of the web's drillOrder.ts, run.ts and routes.ts (the drill sets, their addresses and
// placeLabel) over a few drill histories built from the bundled bank, for every role and topic.
// Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/drill-order.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

const all = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
const points = (hits: number, partials = 0) =>
  Array.from({ length: 10 }, (_, i) => (i < hits ? 'hit' : i < hits + partials ? 'partial' : 'missed'))
const record = (hits: number, at: number): DrillRecord => ({
  verdict: 'almost',
  at,
  attempts: [{ at, verdict: 'almost', points: points(hits) as never }],
})
const build = (f: (i: number) => DrillRecord | undefined) =>
  Object.fromEntries(
    all.flatMap((x, i) => {
      const r = f(i)
      return r ? [[x.id, r]] : []
    }),
  ) as Record<string, DrillRecord>

// Times are distinct, so History's order is the same everywhere.
const PATTERNS: Record<string, Record<string, DrillRecord>> = {
  empty: {},
  mixed: build((i) => (i % 3 === 0 ? undefined : record((i * 7) % 11, 1_000_000 + i * 997))),
  strong: build((i) => (i % 5 === 0 ? undefined : record(i % 7 === 0 ? 3 : 10, 2_000_000 + i * 991))),
  full: build((i) => record(10, 3_000_000 + i * 983)),
}
const starred = Object.fromEntries(all.filter((_, i) => i % 97 === 5).map((x) => [x.id, true]))
const FROMS = [undefined, '/home', '/home/path', '/questions?list=sets']

const numbers = (xs: { number: string }[]) => xs.map((x) => x.number)
const upNextOf = (role: never, topic: Chapter, drills: Record<string, DrillRecord>, from?: string) => upNext(role, topic, drills, from)

test('drill order goldens', () => {
  const cases = ROLES.flatMap((role) =>
    Object.entries(PATTERNS).flatMap(([pattern, drills]) =>
      CHAPTERS.map((topic) => {
        const sets = Object.fromEntries(SET_TIERS.map((t) => [t, setQuestions(role, topic, t)]))
        return {
          role,
          pattern,
          topic,
          upNext: FROMS.map((from) => upNextOf(role as never, topic, drills, from)),
          sets: Object.fromEntries(SET_TIERS.map((t) => [t, numbers(sets[t])])),
          tierStart: Object.fromEntries(SET_TIERS.map((t) => [t, sets[t].length ? tierStart(sets[t], drills).number : null])),
          setStart: Object.fromEntries(SET_TIERS.map((t) => [t, setStartUrl(role, topic, t, drills, '/home')])),
          redo: numbers(redoQuestions(role, topic, drills)),
          redoStart: redoStartUrl(role, topic, drills, '/home/path'),
          weight: topicWeight(role, TOPIC_QUESTIONS[topic]),
        }
      }),
    ),
  )

  const topics = ROLES.flatMap((role) =>
    CHAPTERS.map((topic) => {
      const lessons = CURRICULA[topic].flatMap((s) => s.lessons.map((l) => l.id))
      return {
        role,
        topic,
        ordered: orderedTopics(role, topic).map((s) => ({
          lesson: s.lesson.id,
          row: s.row,
          questions: numbers(s.questions),
        })),
        rare: rareTopics(role, topic).map((s) => ({ lesson: s.lesson.id, row: s.row })),
        drill: Object.fromEntries(lessons.map((l) => [l, numbers(drillQuestions(role, topic, l))])),
        extra: Object.fromEntries(lessons.map((l) => [l, numbers(extraQuestions(role, topic, l))])),
      }
    }),
  )

  // Every kind of set, for the first topic with questions, per role and history.
  const setCases = ROLES.flatMap((role) =>
    Object.entries(PATTERNS).flatMap(([pattern, drills]) => {
      const topic = chaptersFor(role).find((t) => setQuestions(role, t, 'usually').length)!
      const lesson = orderedTopics(role, topic)[0].lesson.id
      const sets: DrillSet[] = [
        { kind: 'core', topic },
        { kind: 'depth', topic },
        { kind: 'redo', topic },
        { kind: 'lesson', topic, lesson },
        { kind: 'extra', topic, lesson },
        { kind: 'starred' },
        { kind: 'story' },
        { kind: 'stories' },
      ]
      return sets.map((set) => ({
        role,
        pattern,
        set: drillSetParam(set),
        questions: numbers(drillSetQuestions(role, set, drills, starred)),
      }))
    }),
  )

  const history = ROLES.flatMap((role) =>
    Object.entries(PATTERNS).map(([pattern, drills]) => ({ role, pattern, history: drillHistory(role, drills) })),
  )

  const urlSets: DrillSet[] = [
    { kind: 'core', topic: 'Accounting' },
    { kind: 'depth', topic: 'M&A' },
    { kind: 'redo', topic: 'Financial Modeling / Excel Logic' },
    { kind: 'lesson', topic: 'LBO / Sponsors', lesson: 'lbo-1' },
    { kind: 'extra', topic: 'Industry / Deal Judgment', lesson: 'ind-2' },
    { kind: 'starred' },
    { kind: 'story' },
    { kind: 'stories' },
  ]
  const urls = urlSets.flatMap((set) =>
    FROMS.map((from) => ({
      set: drillSetParam(set),
      number: 'ACC-12',
      from: from ?? null,
      url: drillSetUrl(set, 'ACC-12', from),
      name: set.kind === 'core' || set.kind === 'depth' ? setName(set.topic, set.kind === 'core' ? 'always' : 'usually') : null,
    })),
  )
  const parse = [
    'core:accounting', 'depth:ma', 'redo:valuation', 'lesson:lbo:lbo-1', 'extra:ind:ind-2', 'starred', 'story', 'stories',
    'core', 'core:nope', 'core:all', 'core:accounting:acc-1', 'lesson:lbo', 'extra:lbo', 'starred:accounting', 'story:x',
    'unknown', '', 'lesson:lbo:lbo-1:more',
  ].map((raw) => ({ raw, set: parseDrillSet(raw) && drillSetParam(parseDrillSet(raw)!), valid: parseDrillSet(raw) !== null }))

  const paths = [
    null, undefined, '', '/home', '/home?plan', '/home/path', '/home/path?x=1', '/home/achievements', '/progress', '/report-card',
    '/focus-areas', '/sessions', '/sessions?topic=valuation', '/sessions/acc-fs-1', '/mock-interviews', '/mock-interviews/new',
    '/mock-interviews/abc', '/questions', '/questions?list=drills', '/questions?list=drills&topic=ma', '/questions?list=mine',
    '/questions?list=sets', '/questions?list=set&set=abc', '/questions?list=teasers&game=group-it', '/questions?topic=valuation',
    '/questions/ACC-12?set=core%3Aaccounting&from=%2Fhome', '/questions?list=yours', '/coach', '/ask', '/resume-builder', '/nowhere',
  ]
  const labels = paths.map((p) => [p ?? null, placeLabel(p)])

  // A run: frozen at its start, then drilled.
  vi.useFakeTimers({ toFake: ['Date'] })
  vi.setSystemTime(5_000_000)
  const view = (set: DrillSet, from: string | null): QuestionView => ({
    yours: false,
    topic: null,
    tiers: [],
    q: '',
    difficulties: [],
    scores: [],
    tags: [],
    starred: false,
    concept: null,
    page: 1,
    drillSet: set,
    from,
  })
  const keys = urlSets.flatMap((set) =>
    FROMS.map((from) => ({
      set: drillSetParam(set),
      from: from ?? null,
      key: runKey(view(set, from ?? null)),
      url: questionsUrl(view(set, from ?? null)),
    })),
  )
  const xs = setQuestions('Investment Banking', 'Accounting', 'always').slice(0, 6)
  const before: Record<string, DrillRecord> = {
    [xs[1].id]: record(4, 4_000_000),
    [xs[2].id]: record(10, 4_000_000),
    [xs[3].id]: record(8, 4_000_000),
  }
  const key = keys[0].key
  const run = startRun(key, xs, before)
  // Afterwards: the first drilled (none -> almost), the second up to Almost There, the third
  // Nailed It -> Shaky (down), the fourth untouched, the fifth drilled before the run started.
  const after: Record<string, DrillRecord> = {
    ...before,
    [xs[0].id]: record(8, 5_000_100),
    [xs[1].id]: record(8, 5_000_200),
    [xs[2].id]: record(2, 5_000_300),
    [xs[4].id]: record(10, 4_999_999),
  }
  const kept = runFor(key, xs.slice(1), {}, xs[2].number, false)
  const fresh = runFor(key, xs.slice(1), {}, xs[2].number, true)
  vi.useRealTimers()
  out('drill-order.json', {
    DRILLS_URL,
    patterns: PATTERNS,
    starred,
    cases,
    topics,
    setCases,
    history,
    urls,
    parse,
    labels,
    run: {
      key,
      numbers: xs.map((x) => x.number),
      started: run,
      summary: runSummary(run, after),
      beforeSummary: runSummary(run, before),
      keptNumbers: kept.numbers,
      freshNumbers: fresh.numbers,
    },
    keys,
  })
}, 120_000)
