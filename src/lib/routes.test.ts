import { expect, test } from 'vitest'
import { CHAPTERS } from '@/data/curriculum'
import {
  movedHome,
  parseDrillSet,
  drillSetParam,
  placeLabel,
  questionsUrl,
  readQuestionView,
  setsUrl,
  topicFromSlug,
  type DrillSet,
  type QuestionView,
} from './routes'

const read = (query: string) => readQuestionView(new URLSearchParams(query))
const blank: QuestionView = {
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
}

test('every drill set round-trips through its address', () => {
  const sets: DrillSet[] = [
    ...CHAPTERS.flatMap((topic) => [
      { kind: 'core' as const, topic },
      { kind: 'depth' as const, topic },
    ]),
    { kind: 'lesson', topic: 'LBO / Sponsors', lesson: 'lbo-1' },
    { kind: 'starred' },
    { kind: 'story' },
    { kind: 'stories' },
  ]
  for (const drillSet of sets) {
    expect(parseDrillSet(drillSetParam(drillSet))).toEqual(drillSet)
    const url = questionsUrl({ ...blank, drillSet, from: '/progress' }, 'ACC-12', true)
    const view = read(url.split('?')[1])
    expect(view.drillSet).toEqual(drillSet)
    expect(view.from).toBe('/progress')
    expect(questionsUrl(view, 'ACC-12', true)).toBe(url)
  }
  expect(drillSetParam({ kind: 'core', topic: 'Accounting' })).toBe('core:accounting')
  expect(drillSetParam({ kind: 'lesson', topic: 'LBO / Sponsors', lesson: 'lbo-1' })).toBe(
    'lesson:lbo:lbo-1',
  )
  // Redo Shaky and extra practice sets are gone: an old link opens its question as usual
  expect(parseDrillSet('redo:valuation')).toBeNull()
  expect(parseDrillSet('extra:lbo:lbo-1')).toBeNull()
})

test('a drill set carries its category, so a link does not repeat it', () => {
  const url = questionsUrl(
    { ...blank, topic: 'Accounting', drillSet: { kind: 'depth', topic: 'Accounting' } },
    'ACC-1',
  )
  expect(url).toBe('/questions/ACC-1?set=depth%3Aaccounting')
  expect(read('set=depth:accounting').topic).toBe('Accounting')
  // An explicit topic still wins
  expect(read('set=depth:accounting&topic=valuation').topic).toBe('Valuation')
})

test('names that are not sets are ignored', () => {
  for (const raw of [
    '',
    'nope',
    'core',
    'core:nowhere',
    'core:all',
    'core:accounting:x',
    'lesson:ma',
    'story:ma',
  ])
    expect(parseDrillSet(raw), raw).toBeNull()
  expect(read('set=nope').drillSet).toBeNull()
})

test('study sets keep their address: list=set&set=<id> is a study set, not a drill set', () => {
  const view = read('list=set&set=core:accounting')
  expect(view.set).toBe('core:accounting')
  expect(view.drillSet).toBeNull()
  expect(setsUrl('abc', 'ACC-1')).toBe('/questions/ACC-1?list=set&set=abc')
  expect(questionsUrl(read('list=set&set=abc'), 'ACC-1')).toBe('/questions/ACC-1?list=set&set=abc')
  expect(read('list=sets').set).toBe('')
  expect(read('set=core:accounting').set).toBeNull()
})

test('from is a path inside the app, never another address', () => {
  expect(read('from=/progress').from).toBe('/progress')
  expect(read('from=/questions%3Flist%3Ddrills').from).toBe('/questions?list=drills')
  for (const raw of [
    'https://evil.test',
    '//evil.test',
    '/\\evil.test',
    '/\t/evil.test',
    'progress',
    'javascript:alert(1)',
  ])
    expect(read(`from=${encodeURIComponent(raw)}`).from, raw).toBeNull()
  expect(read('').from).toBeNull()
})

test('outside=1 shows the questions never asked for the role, and only then is it written', () => {
  expect(read('topic=ma&outside=1').outside).toBe(true)
  expect(read('topic=ma&outside=0').outside).toBe(false)
  expect(questionsUrl({ ...blank, topic: 'M&A', outside: true })).toBe(
    '/questions?topic=ma&outside=1',
  )
  expect(questionsUrl({ ...blank, topic: 'M&A', outside: false })).toBe('/questions?topic=ma')
})

test('options within a filter add up: frequency, difficulty and score each take several', () => {
  const view = read('tier=always,sometimes&difficulty=hard,easy&score=none,shaky&tag=weak')
  expect(view.tiers).toEqual(['always', 'sometimes'])
  expect(view.difficulties).toEqual(['easy', 'hard'])
  expect(view.scores).toEqual(['none', 'shaky'])
  expect(questionsUrl(view)).toBe(
    '/questions?tier=always%2Csometimes&difficulty=easy%2Chard&score=none%2Cshaky&tag=weak',
  )
  // Older links still land on the new names, now all of them
  expect(read('tier=must-know,essential').tiers).toEqual(['always', 'usually'])
  expect(read('score=0-4,8-10').scores).toEqual(['shaky', 'almost'])
})

test('the place a drill came from is named for Back', () => {
  expect(placeLabel('/home')).toBe('Home')
  expect(placeLabel('/path')).toBe('Path')
  // Home's old Your path is Path now
  expect(placeLabel('/home/path')).toBe('Path')
  expect(movedHome('/home/path?x=1')).toBe('/path?x=1')
  expect(movedHome('/progress/path')).toBe('/path')
  expect(movedHome('/home/pathway')).toBeNull()
  expect(placeLabel('/progress')).toBe('Home')
  expect(placeLabel('/questions?list=drills')).toBe('All questions')
  expect(placeLabel('/questions')).toBe('All questions')
  expect(placeLabel('/questions?list=yours&topic=ma')).toBe('All questions')
  expect(placeLabel('/questions?topic=ma')).toBe('All questions')
  expect(placeLabel('/questions?list=teasers')).toBe('Brain Teasers')
  expect(placeLabel('/sessions/acc-fs-1')).toBe('Study session')
  expect(placeLabel(null)).toBe('Questions')
})

test('an old list=yours link is All questions on the always- and often-asked, keeping its filters', () => {
  const view = read('list=yours&topic=valuation&score=none')
  expect(view.yours).toBe(false)
  expect(view.tiers).toEqual(['always', 'usually'])
  expect(view.topic).toBe('Valuation')
  expect(questionsUrl(view, 'VAL-3')).toBe(
    '/questions/VAL-3?topic=valuation&tier=always%2Cusually&score=none',
  )
  // An explicit frequency is kept as it is; callers that ask for the role's list by name get the same
  expect(read('list=yours&tier=always').tiers).toEqual(['always'])
  expect(questionsUrl({ ...blank, yours: true, topic: 'M&A' })).toBe(
    '/questions?topic=ma&tier=always%2Cusually',
  )
})

test('an old list=drills link is All questions, keeping its topic; Brain Teasers has its own address', () => {
  const drills = read('list=drills&topic=lbo')
  expect(drills.topic).toBe('LBO / Sponsors')
  expect(drills.teasers).toBeNull()
  expect(drills.mine).toBe(false)
  expect(drills.set).toBeNull()
  expect(questionsUrl(drills)).toBe('/questions?topic=lbo')
  expect(questionsUrl(read('list=drills'))).toBe('/questions')

  const teasers = read('list=teasers&game=order-up&day=2026-10-09&week=2026-10-05')
  expect(teasers.teasers).toEqual({ game: 'order-up', day: '2026-10-09', week: '2026-10-05' })
  expect(questionsUrl(teasers)).toBe(
    '/questions?list=teasers&game=order-up&day=2026-10-09&week=2026-10-05',
  )
  expect(questionsUrl({ ...blank, teasers: {} })).toBe('/questions?list=teasers')
  // A game that does not exist is ignored
  expect(read('list=teasers&game=nope').teasers?.game).toBeUndefined()
  expect(read('topic=ma').teasers).toBeNull()
})

test("old Home addresses with a query move too, and built-in object names aren't topics", () => {
  expect(movedHome('/progress?plan')).toBe('/home?plan')
  expect(movedHome('/report-card#x')).toBe('/home#x')
  expect(movedHome('/progressive')).toBeNull()
  for (const name of ['constructor', 'toString', 'valueOf', '__proto__'])
    expect(topicFromSlug(name)).toBeNull()
  expect(topicFromSlug('lbo')).toBe('LBO / Sponsors')
})
