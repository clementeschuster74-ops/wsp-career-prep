import { afterEach, expect, test, vi } from 'vitest'
import { setQuestions } from '@/data/drillOrder'
import type { DrillRecord } from '@/data/progress'
import { clearRun, getRun, runFor, runKey, runSummary, startRun } from './run'
import { questionsUrl, type QuestionView } from './routes'

const view: QuestionView = {
  yours: false,
  topic: 'Accounting',
  tiers: [],
  q: '',
  difficulties: [],
  scores: [],
  tags: [],
  starred: false,
  concept: null,
  page: 1,
  drillSet: { kind: 'core', topic: 'Accounting' },
  from: '/progress',
}
const key = runKey(view)
// A drill at `hits` of 10 key points, made at `at`.
const scored = (hits: number, at = 1): DrillRecord => ({
  verdict: 'almost',
  at,
  attempts: [
    {
      at,
      verdict: 'almost',
      points: Array.from({ length: 10 }, (_, i) => (i < hits ? 'hit' : 'missed')),
    },
  ],
})
const xs = setQuestions('Investment Banking', 'Accounting', 'always').slice(0, 4)

afterEach(() => {
  sessionStorage.clear()
  vi.restoreAllMocks()
})

test('a run is kept under the drill’s address without the question, with the bands at the start', () => {
  expect(key).toBe(`run:${questionsUrl(view)}`)
  expect(key).toBe('run:/questions?set=core%3Aaccounting&from=%2Fprogress')
  const run = startRun(key, xs, { [xs[1].id]: scored(4), [xs[2].id]: scored(10) })
  expect(run.numbers).toEqual(xs.map((x) => x.number))
  expect(run.before).toEqual({
    [xs[0].number]: 'none',
    [xs[1].number]: 'shaky',
    [xs[2].number]: 'nailed',
    [xs[3].number]: 'none',
  })
  expect(getRun(key)).toEqual(run)
  clearRun(key)
  expect(getRun(key)).toBeNull()
})

test('a drill carries on with its frozen order unless it is started afresh', () => {
  const first = runFor(key, xs, {}, xs[0].number, true)
  // The set has changed since (a question dropped out of it), but this drill keeps its order
  const later = runFor(key, xs.slice(1), {}, xs[2].number, false)
  expect(later).toEqual(first)
  // drill=1 starts a new run, and so does a question the run doesn't hold
  expect(runFor(key, xs.slice(1), {}, xs[2].number, true).numbers).toEqual(
    xs.slice(1).map((x) => x.number),
  )
  expect(runFor(key, xs, {}, 'MKT-1', false).numbers).toEqual(xs.map((x) => x.number))
})

test('the Finish summary counts what was drilled, came up a band, and reached Nailed It', () => {
  const before = { [xs[0].id]: scored(4, 1), [xs[1].id]: scored(8, 1), [xs[2].id]: scored(3, 1) }
  const run = startRun(key, xs, before)
  const at = run.at + 1
  const after = {
    [xs[0].id]: scored(9, at), // Shaky to Almost There
    [xs[1].id]: scored(10, at), // Almost There to Nailed It
    [xs[2].id]: scored(3, at), // drilled again, still Shaky: not up
    // xs[3] left alone
  }
  expect(runSummary(run, after)).toEqual({ total: 4, drilled: 3, up: 2, nailed: 1 })
  // A question not drilled before that now scores counts as coming up from Not Drilled
  expect(runSummary(run, { ...after, [xs[3].id]: scored(2, at) }).up).toBe(3)
  expect(runSummary(run, before)).toEqual({ total: 4, drilled: 0, up: 0, nailed: 0 })
})

test('blocked or broken storage never throws', () => {
  vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
    throw new Error('blocked')
  })
  vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
    throw new Error('blocked')
  })
  vi.spyOn(Storage.prototype, 'removeItem').mockImplementation(() => {
    throw new Error('blocked')
  })
  expect(startRun(key, xs, {}).numbers).toHaveLength(4)
  expect(getRun(key)).toBeNull()
  expect(() => clearRun(key)).not.toThrow()
  vi.restoreAllMocks()
  sessionStorage.setItem(key, '{not json')
  expect(getRun(key)).toBeNull()
  sessionStorage.setItem(key, '{"nope":1}')
  expect(getRun(key)).toBeNull()
})
