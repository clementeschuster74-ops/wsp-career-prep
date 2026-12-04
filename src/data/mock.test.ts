import {
  answerSeconds,
  BEHAVIORAL,
  DEFAULT_SETUP,
  FORMATS,
  interviewPool,
  listSetup,
  MAX_COUNT,
  roundOpening,
  setupLine,
  setupSentence,
  nextTarget,
  pickNext,
  sourceQuestions,
  topicOf,
  type MockSetup,
} from './mock'
import { nextQuestion, startMock } from './mockRun'
import { questionByNumber, TOPIC_QUESTIONS } from './questions'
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

test('a fixed list is the whole pool: each question once, behavioral first, never topped up', () => {
  const ib = 'Investment Banking'
  const numbers = ['VAL-3', 'ACC-1', 'BEH-1', 'ACC-6']
  const setup = listSetup({ name: 'Valuation drills', numbers })
  expect(setup).toMatchObject({ count: 4, whole: true, difficulty: 'adaptive', mix: 'full' })
  const { pool, toppedUp } = interviewPool(setup, ib, empty)
  expect(pool.map((x) => x.number).sort()).toEqual([...numbers].sort())
  expect(toppedUp).toBe(0)

  const m = startMock(setup, ib, empty)
  const asked = [m.current!.number]
  expect(asked).toEqual(['BEH-1'])
  for (let i = 1; i < numbers.length; i++) {
    m.rounds[0].answers.push({ number: m.current!.number, asked: 'q', score: 5, takeaway: '' })
    const next = nextQuestion(m, ib, empty)!
    m.current = { number: next.question.number, asked: next.asked, followUp: false }
    asked.push(next.question.number)
  }
  expect([...asked].sort()).toEqual([...numbers].sort())
  m.rounds[0].answers.push({ number: m.current!.number, asked: 'q', score: 5, takeaway: '' })
  expect(nextQuestion(m, ib, empty)).toBeUndefined()
})

test('a fixed list is named, and one longer than a mock can ask says how much of it is', () => {
  const ib = 'Investment Banking'
  const short = listSetup({ name: 'Valuation drills', numbers: ['VAL-3', 'ACC-1'] })
  expect(setupSentence(short, ib)).toBe(
    '“Valuation drills” for Investment Banking, all 2 questions, adaptive difficulty',
  )
  expect(setupLine(short)).toBe('Valuation drills · Adaptive · All 2')
  const numbers = TOPIC_QUESTIONS.Accounting.slice(0, MAX_COUNT + 5).map((x) => x.number)
  const long = listSetup({ name: 'Everything', numbers })
  expect(long).toMatchObject({ count: MAX_COUNT, whole: false })
  expect(setupSentence(long, ib)).toContain(`${MAX_COUNT} of its ${numbers.length} questions`)
})

test('interviews draw from the role’s list: everything on it, and always-asked ones not tried', () => {
  const ib = 'Investment Banking'
  const listed = sourceQuestions('all', ib, empty)
  expect(listed.length).toBeGreaterThan(100)
  expect(listed.every((x) => tierOf(ib, x) !== 'other')).toBe(true)
  const notTried = sourceQuestions('not-tried', ib, empty)
  expect(notTried.length).toBe(listed.filter((x) => tierOf(ib, x) === 'always').length)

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

test('a Coffee chat and a Resume story ask their own script in order, then stop', () => {
  const chat = {
    ...DEFAULT_SETUP,
    mix: 'behavioral' as const,
    format: 'coffee-chat' as const,
    count: 4,
  }
  const m = startMock(chat, 'Investment Banking', empty)
  expect(m.rounds[0].turns[0].text).toBe(
    `${FORMATS['coffee-chat'].opening} Tell me about yourself.`,
  )
  expect(m.current).toMatchObject({ number: 'BEH-2', followUp: false, at: m.startedAt })
  const asked = [m.current!.number]
  for (const n of FORMATS['coffee-chat'].script.slice(0, 3)) {
    m.rounds[0].answers.push({ number: n, asked: '', score: 8, takeaway: '' })
    m.current = undefined
    const next = nextQuestion(m, 'Investment Banking', empty)
    if (next) asked.push(next.question.number)
  }
  expect(asked).toEqual(FORMATS['coffee-chat'].script)
  m.rounds[0].answers.push({ number: 'BEH-10', asked: '', score: 8, takeaway: '' })
  expect(nextQuestion(m, 'Investment Banking', empty)).toBeUndefined()

  const story = startMock(
    { ...DEFAULT_SETUP, mix: 'behavioral', format: 'resume-story', count: 1 },
    'Private Equity',
    empty,
  )
  expect(story.current!.number).toBe('BEH-1')
  expect(roundOpening(story, 0)).toBe(FORMATS['resume-story'].opening)
})

test('a format sets the answer clock and names itself', () => {
  expect(answerSeconds({})).toBe(120)
  expect(answerSeconds({ format: 'coffee-chat' })).toBe(90)
  expect(answerSeconds({ format: 'resume-story' })).toBe(120)
  expect(setupLine({ ...DEFAULT_SETUP, format: 'coffee-chat' })).toBe('Coffee chat')
})

test('a saved setup with an unknown mix, source, topic or target falls back instead of throwing', () => {
  const ib = 'Investment Banking'
  const odd = {
    ...DEFAULT_SETUP,
    mix: 'speed-round',
    source: 'bookmarked',
    topics: ['Astrology'],
    difficulty: 'mixed',
    length: 'marathon',
  } as unknown as MockSetup
  expect(setupLine(odd)).toBe('Full interview: Astrology · Standard · Standard length')
  expect(setupSentence(odd, ib)).toBe(
    'a full Investment Banking interview on Astrology, about 15 questions, standard difficulty',
  )
  expect(interviewPool(odd, ib, empty).pool.length).toBeGreaterThan(0)
  const m = { ...startMock(DEFAULT_SETUP, ib, empty), setup: odd, target: 'impossible' }
  expect(() => nextQuestion(m as never, ib, empty)).not.toThrow()
  expect(nextQuestion(m as never, ib, empty)).toBeDefined()
})

test('a Superday is described by its own rounds and questions', () => {
  expect(setupSentence({ ...DEFAULT_SETUP, length: 'superday' }, 'Investment Banking')).toContain(
    'Superday, 4 rounds of 6 questions',
  )
})
