import { expect, test } from 'vitest'
import { CHAPTERS, ROLES, type Chapter } from './curriculum'
import {
  DRILLS_URL,
  drillQuestions,
  drillSetQuestions,
  drillSetUrl,
  extraQuestions,
  orderedTopics,
  rareTopics,
  redoQuestions,
  redoStartUrl,
  SET_TIERS,
  setName,
  setQuestions,
  setStartUrl,
  tierStart,
  topicWeight,
  upNext,
} from './drillOrder'
import type { DrillRecord } from './progress'
import { questionByNumber, TOPIC_QUESTIONS } from './questionIndex'
import { askTierOf, inPrep, yourListFlat } from './relevance'
import { readQuestionView } from '@/lib/routes'

// A drill whose latest attempt hit `hits` of 10 key points: 10 is Nailed It, 7 to 9 Almost There.
const scored = (hits: number): DrillRecord => ({
  verdict: 'almost',
  at: 1,
  attempts: [
    {
      at: 1,
      verdict: 'almost',
      points: Array.from({ length: 10 }, (_, i) => (i < hits ? 'hit' : 'missed')),
    },
  ],
})
const drillsOf = (...entries: [{ id: string }, number][]) =>
  Object.fromEntries(entries.map(([x, hits]) => [x.id, scored(hits)]))
const ib = 'Investment Banking'
const numbers = (xs: { number: string }[]) => xs.map((x) => x.number)
const asUrl = (url: string) => new URL(url, 'https://x.test')

test('Core is a category’s always-asked questions and Depth its often-asked, by number, for every role', () => {
  for (const role of ROLES) {
    for (const topic of CHAPTERS) {
      const core = setQuestions(role, topic, 'always')
      const depth = setQuestions(role, topic, 'usually')
      expect(core.every((x) => askTierOf(role, x) === 'always')).toBe(true)
      expect(depth.every((x) => askTierOf(role, x) === 'usually')).toBe(true)
      expect(numbers(core)).toEqual(
        numbers(TOPIC_QUESTIONS[topic].filter((x) => askTierOf(role, x) === 'always')),
      )
      const sorted = (xs: { number: string }[]) =>
        [...numbers(xs)].sort((a, b) => a.localeCompare(b, undefined, { numeric: true }))
      expect(numbers(core)).toEqual(sorted(core))
      expect(numbers(depth)).toEqual(sorted(depth))
    }
    // Together they are the role's whole prep: nothing rarely asked, nothing never asked
    const sets = CHAPTERS.flatMap((c) => SET_TIERS.flatMap((t) => setQuestions(role, c, t)))
    expect(sets).toHaveLength(yourListFlat(role).length)
    expect(sets.every((x) => inPrep(role, x))).toBe(true)
  }
  expect(setName('Accounting', 'always')).toBe('Core Accounting')
  expect(setName('M&A', 'usually')).toBe('Depth M&A')
})

test('a set picks up at its first undrilled question, else its lowest scoring', () => {
  const xs = setQuestions(ib, 'Accounting', 'always').slice(0, 4)
  expect(tierStart(xs, {})).toBe(xs[0])
  expect(tierStart(xs, drillsOf([xs[0], 9], [xs[1], 4]))).toBe(xs[2])
  // All drilled: the lowest score first, the earlier one on a tie
  expect(tierStart(xs, drillsOf([xs[0], 9], [xs[1], 4], [xs[2], 8], [xs[3], 4]))).toBe(xs[1])

  const topic = 'Accounting'
  const start = (drills: Record<string, DrillRecord>) =>
    asUrl(setStartUrl(ib, topic, 'always', drills)!).pathname
  const all = setQuestions(ib, topic, 'always')
  expect(start({})).toBe(`/questions/${all[0].number}`)
  expect(start(drillsOf([all[0], 5]))).toBe(`/questions/${all[1].number}`)
  // A set with no questions has nowhere to start
  const empty = ROLES.flatMap((r) => CHAPTERS.map((c) => [r, c] as const)).find(
    ([r, c]) => setQuestions(r, c, 'always').length === 0,
  )
  if (empty) expect(setStartUrl(empty[0], empty[1], 'always', {})).toBeNull()
})

test('a set’s drill is a sealed set opened from the Drills tab unless told where from', () => {
  const url = drillSetUrl({ kind: 'core', topic: 'Accounting' }, 'ACC-1')
  expect(url).toBe(
    `/questions/ACC-1?set=core%3Aaccounting&from=${encodeURIComponent(DRILLS_URL)}&drill=1`,
  )
  const view = readQuestionView(asUrl(url).searchParams)
  expect(view.drillSet).toEqual({ kind: 'core', topic: 'Accounting' })
  expect(view.topic).toBe('Accounting')
  expect(view.from).toBe(DRILLS_URL)
  expect(
    asUrl(setStartUrl(ib, 'Valuation', 'usually', {}, '/progress')!).searchParams.get('from'),
  ).toBe('/progress')
})

test('Redo Shaky lists only the category’s Shaky questions in the prep, always asked first', () => {
  const core = setQuestions(ib, 'Accounting', 'always')
  const depth = setQuestions(ib, 'Accounting', 'usually')
  const rare = TOPIC_QUESTIONS.Accounting.find((x) => askTierOf(ib, x) === 'sometimes')!
  const other = setQuestions(ib, 'Valuation', 'always')[0]
  const drills = drillsOf(
    [depth[0], 2], // shaky, often asked
    [core[1], 6], // shaky, always asked
    [core[0], 9], // almost there
    [core[2], 10], // nailed
    [rare, 1], // shaky but not asked enough to be prep
    [other, 0], // shaky in another category
  )
  expect(numbers(redoQuestions(ib, 'Accounting', drills))).toEqual([
    core[1].number,
    depth[0].number,
  ])
  expect(redoQuestions(ib, 'Accounting', {})).toEqual([])
  expect(asUrl(redoStartUrl(ib, 'Accounting', drills)!).pathname).toBe(
    `/questions/${core[1].number}`,
  )
  expect(redoStartUrl(ib, 'Accounting', {})).toBeNull()
  expect(asUrl(redoStartUrl(ib, 'Accounting', drills)!).searchParams.get('set')).toBe(
    'redo:accounting',
  )
})

test('up next in a category: Core, then Depth, then Redo Shaky, then nothing', () => {
  const core = setQuestions(ib, 'Accounting', 'always')
  const depth = setQuestions(ib, 'Accounting', 'usually')
  const set = (xs: { id: string }[], hits: number) =>
    xs.map((x): [{ id: string }, number] => [x, hits])
  expect(upNext(ib, 'Accounting', {})).toMatchObject({ kind: 'start', name: 'Core Accounting' })
  expect(upNext(ib, 'Accounting', drillsOf([core[0], 10]))).toMatchObject({
    kind: 'continue',
    name: 'Core Accounting',
    url: expect.stringContaining(`/questions/${core[1].number}?`),
  })
  const coreDone = drillsOf(...set(core, 10))
  expect(upNext(ib, 'Accounting', coreDone)).toMatchObject({
    kind: 'start',
    name: 'Depth Accounting',
  })
  const allDone = drillsOf(...set(core, 10), ...set(depth, 10))
  expect(upNext(ib, 'Accounting', allDone)).toBeNull()
  const oneShaky = { ...allDone, ...drillsOf([depth[2], 3]) }
  expect(upNext(ib, 'Accounting', oneShaky)).toMatchObject({
    kind: 'redo',
    name: 'Redo Shaky',
    url: expect.stringContaining(`/questions/${depth[2].number}?set=redo%3Aaccounting`),
  })
})

test('topics are ordered by how often their questions are asked; topics with none in the prep fold to the end', () => {
  let foldedSomewhere = false
  for (const role of ROLES) {
    for (const topic of CHAPTERS as readonly Chapter[]) {
      const ordered = orderedTopics(role, topic)
      const weights = ordered.map((t) => topicWeight(role, t.questions))
      expect(weights).toEqual([...weights].sort((a, b) => b - a))
      expect(ordered.every((t) => t.questions.length > 0 && inPrep(role, t.questions[0]))).toBe(
        true,
      )
      // always asked first within a topic's drill, then by number
      for (const t of ordered)
        expect(numbers(t.questions)).toEqual(numbers(drillQuestions(role, topic, t.lesson.id)))
      const rareIds = rareTopics(role, topic).map((t) => t.lesson.id)
      foldedSomewhere ||= rareIds.length > 0
      // Rare topics: nothing in the prep, but rarely asked questions to practise
      for (const id of rareIds) {
        expect(ordered.map((t) => t.lesson.id)).not.toContain(id)
        expect(drillQuestions(role, topic, id)).toHaveLength(0)
        expect(extraQuestions(role, topic, id).length).toBeGreaterThan(0)
      }
    }
  }
  expect(foldedSomewhere).toBe(true)

  // Heavier topics first: an always-asked question counts three often-asked ones
  const accounting = orderedTopics(ib, 'Accounting')
  expect(accounting.length).toBeGreaterThan(1)
  const w = (i: number) => topicWeight(ib, accounting[i].questions)
  expect(w(0)).toBeGreaterThanOrEqual(w(accounting.length - 1))
})

test('a drill’s questions in a topic go always asked first, then often asked, each by number', () => {
  const topic = 'Accounting'
  const t = orderedTopics(ib, topic).find((s) => {
    const tiers = new Set(s.questions.map((x) => askTierOf(ib, x)))
    return tiers.has('always') && tiers.has('usually')
  })!
  const tiers = t.questions.map((x) => askTierOf(ib, x))
  expect(tiers).toEqual([...tiers].sort((a, b) => (a === b ? 0 : a === 'always' ? -1 : 1)))
})

test('named sets resolve to their questions', () => {
  const core = setQuestions(ib, 'Accounting', 'always')
  expect(drillSetQuestions(ib, { kind: 'core', topic: 'Accounting' }, {}, {})).toEqual(core)
  const lesson = orderedTopics(ib, 'Accounting')[0].lesson.id
  expect(drillSetQuestions(ib, { kind: 'lesson', topic: 'Accounting', lesson }, {}, {})).toEqual(
    drillQuestions(ib, 'Accounting', lesson),
  )
  const stories = drillSetQuestions(ib, { kind: 'stories' }, {}, {})
  expect(numbers(stories)).toEqual(['BEH-56', 'BEH-8', 'BEH-70', 'BEH-18', 'IND-21'])
  expect(drillSetQuestions(ib, { kind: 'story' }, {}, {})[0].number).toBe('BEH-2')
  // Starred: in the role's topic order, then by number
  const a = questionByNumber('VAL-3')!
  const b = questionByNumber('ACC-9')!
  const c = questionByNumber('ACC-2')!
  expect(
    numbers(
      drillSetQuestions(
        ib,
        { kind: 'starred' },
        {},
        { [a.id]: true, [b.id]: true, [c.id]: true, gone: true },
      ),
    ),
  ).toEqual(['ACC-2', 'ACC-9', 'VAL-3'])
})
