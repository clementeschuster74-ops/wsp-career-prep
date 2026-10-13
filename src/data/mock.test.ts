import {
  BEHAVIORAL,
  DEFAULT_SETUP,
  interviewPool,
  nextTarget,
  pickNext,
  sourceQuestions,
  startMock,
  topicOf,
} from './mock'
import { questionByNumber } from './questions'
import { tierOf } from './relevance'

const empty = { drills: {}, starred: {} }

test('a full interview opens on a behavioral question, then asks technical ones', () => {
  const m = startMock(DEFAULT_SETUP, 'Investment Banking', empty)
  expect(topicOf(questionByNumber(m.current!.number)!)).toBe(BEHAVIORAL)
  expect(m.rounds[0].turns[0].text).toMatch(/^Hi, thanks for coming in\./)

  const { pool } = interviewPool(DEFAULT_SETUP, 'Investment Banking', empty)
  const next = pickNext({
    pool,
    used: new Set(),
    role: 'Investment Banking',
    target: 'medium',
    mix: 'full',
    slot: 1,
    perRound: 15,
  })!
  expect(topicOf(next)).not.toBe(BEHAVIORAL)
})

test('a list that runs short tops up from your list, its own questions first', () => {
  const starred = { [questionByNumber('ACC-5')!.id]: true as const }
  const setup = { ...DEFAULT_SETUP, mix: 'technical' as const, source: 'starred' as const }
  expect(sourceQuestions('starred', 'Investment Banking', { drills: {}, starred })).toHaveLength(1)
  const { pool, toppedUp, own } = interviewPool(setup, 'Investment Banking', {
    drills: {},
    starred,
  })
  expect(toppedUp).toBe(14)
  expect(pool.length).toBeGreaterThan(15)
  const first = pickNext({
    pool,
    used: new Set(),
    role: 'Investment Banking',
    target: 'medium',
    mix: 'technical',
    slot: 0,
    perRound: 15,
    preferred: new Set(own!.map((x) => x.id)),
  })
  expect(first?.number).toBe('ACC-5')
})

test('interviews draw from the role’s list: everything on it, and always-asked ones not tried', () => {
  const ib = 'Investment Banking'
  const listed = sourceQuestions('all', ib, empty)
  expect(listed.length).toBeGreaterThan(100)
  expect(listed.every((x) => tierOf(ib, 'focused', x) !== 'other')).toBe(true)
  const notTried = sourceQuestions('not-tried', ib, empty)
  expect(notTried.length).toBe(listed.filter((x) => tierOf(ib, 'focused', x) === 'always').length)

  // A topic with a short list for the role tops up from the rest of the bank
  const short = { ...DEFAULT_SETUP, mix: 'technical' as const, topics: ['Brainteasers' as const] }
  const { pool, own } = interviewPool(short, ib, empty)
  expect(own.length).toBeLessThan(15)
  expect(pool.length).toBeGreaterThanOrEqual(15)
})

test('adaptive difficulty steps up after a strong answer and down after a weak one', () => {
  expect(nextTarget('adaptive', 'medium', 9)).toBe('hard')
  expect(nextTarget('adaptive', 'medium', 3)).toBe('easy')
  expect(nextTarget('adaptive', 'medium', 6)).toBe('medium')
  expect(nextTarget('standard', 'easy', 10)).toBe('easy')
})
