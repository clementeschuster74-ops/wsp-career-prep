import { expect, test } from 'vitest'
import {
  MILESTONE_QUESTIONS,
  milestones,
  mockKindOfSetup,
  mockResult,
  PASS,
  setQuestions,
  storyQuestions,
} from './behavioral'
import { ROLES } from './curriculum'
import merged from './merged.json'
import type { MockInterview, Progress } from './progress'
import { questionByNumber, TOPIC_QUESTIONS } from './questionIndex'
import { withKeyPoints } from './rubrics'
import { askTierOf } from './relevance'

const blank = {
  drills: {},
  starred: {},
  focus: {},
  sessions: {},
  mocks: {},
  badges: {},
  activeDays: {},
  games: {},
} as unknown as Progress

// A drill on this question, nailed (every point hit) or not.
const drilled = (number: string, nailed: boolean) => {
  const x = withKeyPoints(questionByNumber(number)!)
  const points = (x.keyPoints ?? []).filter((p) => !/^Watch out/.test(p)).map(() => 'hit')
  if (!nailed) points[0] = 'missed'
  return {
    [x.id]: { verdict: 'ready', at: 1, attempts: [{ at: 1, verdict: 'ready', points }] },
  } as unknown as Progress['drills']
}

test('every hard-coded question number is a live question, not one merged away', () => {
  for (const n of MILESTONE_QUESTIONS) {
    expect(questionByNumber(n), n).toBeDefined()
    expect(Object.keys(merged.numbers), n).not.toContain(n)
  }
  expect(MILESTONE_QUESTIONS).toEqual(expect.arrayContaining(['BEH-2', 'BEH-3', 'LBO-53']))
})

test('per role: your story, the four stories, the signature piece and three mocks, none done to start', () => {
  for (const role of ROLES) {
    const m = milestones(role, blank)
    const groups = [...new Set(m.map((x) => x.group))]
    expect(groups).toEqual(['story', 'stories', 'piece', 'mock'])
    expect(m.filter((x) => x.group === 'stories')).toHaveLength(4)
    expect(m.filter((x) => x.group === 'mock').map((x) => x.mock)).toEqual([
      'behavioral',
      'technical',
      'final',
    ])
    expect(m.some((x) => x.done)).toBe(false)
    // No question twice
    const numbers = m.flatMap((x) => (x.number ? [x.number] : []))
    expect(new Set(numbers).size).toBe(numbers.length)
  }
})

test('your story is the always-asked behavioral questions, with Why [role], about you first', () => {
  for (const role of ROLES) {
    const story = storyQuestions(role)
    expect(story[0]).toBe('BEH-2')
    const always = TOPIC_QUESTIONS['Behavioral / Practical Judgment']
      .filter((x) => askTierOf(role, x) === 'always')
      .map((x) => x.number)
    for (const n of always.filter((n) => !setQuestions(role, 'stories').includes(n)))
      expect(story).toContain(n)
  }
  expect(storyQuestions('Investment Banking')).toEqual(
    expect.arrayContaining(['BEH-1', 'BEH-2', 'BEH-3']),
  )
})

test('a milestone is done when its question is nailed on the latest try', () => {
  const about = (p: Progress) =>
    milestones('Investment Banking', p).find((m) => m.number === 'BEH-2')!.done
  expect(about({ ...blank, drills: drilled('BEH-2', false) })).toBe(false)
  expect(about({ ...blank, drills: drilled('BEH-2', true) })).toBe(true)
})

// A question that isn't always-asked for Investment Banking, so a low score on it can't fail a mock.
const FILLER = TOPIC_QUESTIONS['Brainteasers'].find(
  (x) => askTierOf('Investment Banking', x) !== 'always',
)!.number
const answer = (number: string, score: number) => ({ number, asked: '', score, takeaway: '' })
const mock = (mix: string, scores: number[], extra = {}, numbers: string[] = []) =>
  ({
    id: 'm',
    role: 'Investment Banking',
    setup: {
      mix,
      topics: [],
      source: 'all',
      difficulty: 'adaptive',
      length: 'interview',
      ...extra,
    },
    startedAt: 1,
    updatedAt: 1,
    done: true,
    target: 'standard',
    rounds: [{ turns: [], answers: scores.map((s, i) => answer(numbers[i] ?? FILLER, s)) }],
  }) as unknown as MockInterview
const passed = (m: MockInterview) =>
  milestones('Investment Banking', { ...blank, mocks: { m } })
    .filter((x) => x.group === 'mock' && x.done)
    .map((x) => x.id)

test('mocks count by kind', () => {
  expect(passed(mock('behavioral', [8, 8, 7, 9]))).toEqual(['mock-behavioral'])
  expect(passed(mock('behavioral', [8, 8, 3, 3]))).toEqual([])
  expect(passed(mock('behavioral', [8, 8, 7, 9], { format: 'coffee-chat' }))).toEqual([])
  expect(passed(mock('technical', [8, 8, 7, 9]))).toEqual(['mock-technical'])
  // One category's mock isn't a technical mock
  expect(passed(mock('technical', [8, 8, 7, 9], { topics: ['Accounting'] }))).toEqual([])
  expect(passed(mock('full', [8, 8, 7, 9], { length: 'superday' }))).toEqual(['mock-final'])
  expect(passed(mock('full', [8, 8, 7, 9], { difficulty: 'advanced' }))).toEqual(['mock-final'])
  expect(passed(mock('full', [8, 8, 7, 9]))).toEqual([])
  // A fixed list of chosen questions isn't any of the role's mocks, whatever its difficulty
  const list = { list: { name: 'Mine', numbers: ['ACC-1'] } }
  expect(passed(mock('full', [8, 8, 7, 9], { difficulty: 'advanced', ...list }))).toEqual([])
  expect(mockKindOfSetup({ mix: 'full', topics: [], difficulty: 'adaptive' })).toBeNull()
})

test('the pass rule: finished, at least 4 answers, 75% Almost There or better, no always-asked Shaky', () => {
  const result = (m: MockInterview) => mockResult('Investment Banking', m)
  expect(PASS).toEqual({ share: 0.75, min: 4 })
  // Three answers is too short, however good
  expect(result(mock('behavioral', [10, 10, 10])).passed).toBe(false)
  expect(result(mock('behavioral', [10, 10, 10, 10])).passed).toBe(true)
  // 3 of 4 is exactly 75%; 7 is the lowest Almost There score, 6 is Shaky
  expect(result(mock('behavioral', [7, 7, 7, 6])).passed).toBe(true)
  expect(result(mock('behavioral', [7, 7, 6, 6])).passed).toBe(false)
  // Not finished
  expect(result({ ...mock('behavioral', [10, 10, 10, 10]), done: false }).passed).toBe(false)
  // One always-asked question Shaky fails it, however good the rest; any other Shaky doesn't
  const always = 'BEH-2'
  const rest = [10, 10, 10, 10, 10, 10, 10]
  const withShaky = (n: string) =>
    mock('behavioral', [...rest, 3], {}, [...rest.map(() => FILLER), n])
  expect(result(withShaky(always))).toMatchObject({
    good: 7,
    answers: 8,
    shakyAlways: 1,
    passed: false,
  })
  expect(result(withShaky(FILLER))).toMatchObject({ shakyAlways: 0, passed: true })
  // Said in the checklist: the best try so far
  const near = milestones('Investment Banking', {
    ...blank,
    mocks: { m: mock('behavioral', [...rest, 3], {}, [...rest.map(() => FILLER), always]) },
  }).find((x) => x.id === 'mock-behavioral')!
  expect(near.detail).toBe('Best 7 of 8 · 1 shaky')
})
