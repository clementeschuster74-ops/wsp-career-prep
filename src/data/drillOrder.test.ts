import { expect, test } from 'vitest'
import { CHAPTERS, ROLES } from './curriculum'
import {
  drillQuestions,
  drillSetQuestions,
  drillSetUrl,
  SET_TIERS,
  setName,
  setQuestions,
  setUrl,
  tierStart,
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
})

test('a set’s drill is a sealed set opened from All questions unless told where from', () => {
  const url = drillSetUrl({ kind: 'core', topic: 'Accounting' }, 'ACC-1')
  expect(url).toBe('/questions/ACC-1?set=core%3Aaccounting&from=%2Fquestions&drill=1')
  const view = readQuestionView(asUrl(url).searchParams)
  expect(view.drillSet).toEqual({ kind: 'core', topic: 'Accounting' })
  expect(view.topic).toBe('Accounting')
  expect(view.from).toBe('/questions')
  expect(asUrl(setUrl('Valuation', 'usually', 'VAL-1', '/progress')).searchParams.get('from')).toBe(
    '/progress',
  )
})

test('a drill’s questions in a topic go always asked first, then often asked, each by number', () => {
  const topic = 'Accounting'
  const lesson = TOPIC_QUESTIONS[topic].find((x) => {
    const tiers = new Set(
      TOPIC_QUESTIONS[topic].filter((y) => y.lesson === x.lesson).map((y) => askTierOf(ib, y)),
    )
    return tiers.has('always') && tiers.has('usually')
  })!.lesson
  const tiers = drillQuestions(ib, topic, lesson).map((x) => askTierOf(ib, x))
  expect(tiers).toEqual([...tiers].sort((a, b) => (a === b ? 0 : a === 'always' ? -1 : 1)))
})

test('named sets resolve to their questions', () => {
  const core = setQuestions(ib, 'Accounting', 'always')
  expect(drillSetQuestions(ib, { kind: 'core', topic: 'Accounting' }, {})).toEqual(core)
  const lesson = TOPIC_QUESTIONS.Accounting.find((x) => inPrep(ib, x))!.lesson
  expect(drillSetQuestions(ib, { kind: 'lesson', topic: 'Accounting', lesson }, {})).toEqual(
    drillQuestions(ib, 'Accounting', lesson),
  )
  const stories = drillSetQuestions(ib, { kind: 'stories' }, {})
  expect(numbers(stories)).toEqual(['BEH-56', 'BEH-8', 'BEH-70', 'BEH-18', 'IND-21'])
  expect(drillSetQuestions(ib, { kind: 'story' }, {})[0].number).toBe('BEH-2')
  // Starred: in the role's topic order, then by number
  const a = questionByNumber('VAL-3')!
  const b = questionByNumber('ACC-9')!
  const c = questionByNumber('ACC-2')!
  expect(
    numbers(
      drillSetQuestions(
        ib,
        { kind: 'starred' },
        { [a.id]: true, [b.id]: true, [c.id]: true, gone: true },
      ),
    ),
  ).toEqual(['ACC-2', 'ACC-9', 'VAL-3'])
})
