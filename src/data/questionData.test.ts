import { expect, test, vi } from 'vitest'
import { CHAPTERS, CURRICULA, ROLES, chaptersFor, type Role } from './curriculum'
import { QUESTIONS, questionById, questionByNumber, matchesSearch } from './questions'
import { listQuestions, yourList, topicQuestionsFor } from './relevance'
import { conceptsOf } from './focus'
import * as info from './questionIndex'
import { QUESTION_INFO } from './questionText'
import * as bank from './questions'
import * as progress from './progress'
import projectedConcepts from 'virtual:wsp-data/concepts'
import projectedTags from 'virtual:wsp-data/tags'
import projectedGoals from 'virtual:wsp-data/goals'
import { conceptItem, syllabusWithGoals } from './goals'
import { withKeyPoints } from './rubrics'
import { syllabusFor } from './syllabus'
import { normalize } from '@/lib/utils'
import type { Question } from './questionMeta'
import merged from './merged.json'

const source = import.meta.glob<Question[]>('./questions/*.json', {
  eager: true,
  import: 'default',
})
const variants = import.meta.glob<(Question & { title?: string })[]>('./variants/*.json', {
  eager: true,
  import: 'default',
})
const original = Object.fromEntries(
  Object.entries(source).map(([path, questions]) => {
    const section = path.replace(/^.*\/|\.json$/g, '')
    const reviewed = variants[`./variants/${section}.json`]
    const ids = Object.fromEntries(questions.map((x) => [x.number, x.id]))
    return [
      section,
      reviewed
        ? reviewed.map(({ title: _title, ...x }) => ({ ...x, id: ids[x.number] ?? x.id }))
        : questions,
    ]
  }),
)

test('derived bank reassembles all 1852 effective questions and aliases in source order', () => {
  expect(Object.keys(QUESTIONS)).toEqual(Object.keys(original))
  expect(QUESTIONS).toEqual(original)
  expect(Object.values(QUESTIONS).flat()).toHaveLength(1852)
  for (const [section, questions] of Object.entries(original)) {
    // With their wording (data/questionIndex.test.ts covers the questions without it), the
    // questions never carry the lazy answer side or the key points, which come back from the
    // rubrics for whatever scores an answer.
    const eager = questions.map(
      ({ a: _a, framework: _f, coachTip: _t, keyPoints: _k, ...info }) => info,
    )
    expect(QUESTION_INFO[section]).toEqual(eager)
    for (const [i, x] of questions.entries()) {
      expect(withKeyPoints(QUESTION_INFO[section][i])).toEqual({
        ...eager[i],
        keyPoints: x.keyPoints,
      })
      expect(withKeyPoints(x)).toEqual(x)
      expect(questionById(x.id)).toEqual(x)
      for (const n of [x.number, ...(x.aliases ?? [])])
        expect(questionByNumber(n.toLowerCase())).toBe(questionById(x.id))
    }
  }
})

test('normalized search preserves exact ordered results for diverse and answer-only queries', () => {
  const queries = [
    '',
    'net income',
    'ETFs',
    'SWAPS',
    'DCF',
    'ACC-12',
    'Cash',
    '3.5%',
    '$100',
    'EBITDA',
    'watch out:',
    'über',
    'zzzznotfound',
    'private equity',
    'capex',
  ]
  for (const x of Object.values(original)
    .flat()
    .filter((_, i) => i % 173 === 0))
    queries.push(x.a.slice(15, 45))
  for (const chapter of CHAPTERS) {
    const list = CURRICULA[chapter].flatMap((s) => original[s.id] ?? [])
    for (const query of queries) {
      const q = normalize(query.trim())
      expect(list.filter((x) => matchesSearch(questionById(x.id)!, q)).map((x) => x.id)).toEqual(
        list
          .filter(
            (x) =>
              !q ||
              normalize(`${x.number} ${[x.q, ...(x.variants ?? [])].join(' ')} ${x.a}`).includes(q),
          )
          .map((x) => x.id),
      )
    }
  }
})

test('edited own questions never reuse old search text', () => {
  const x: Question = {
    id: 'mine-synthetic',
    number: 'MY-1',
    lesson: '',
    q: 'First prompt',
    a: 'First answer',
    difficulty: 'easy',
  }
  expect(matchesSearch(x, 'first')).toBe(true)
  const edited = { ...x, q: 'Second prompt', a: 'Second answer' }
  expect(matchesSearch(edited, 'first')).toBe(false)
  expect(matchesSearch(edited, 'second')).toBe(true)
})

// Read the ratings independently of relevance.ts so all six roles exercise distinct candidate lists.
type Rating = 'always' | 'usually' | 'sometimes' | 'never'
const tierFiles = import.meta.glob<Record<string, { tiers: Record<Role, Rating> }>>(
  './askTiers/*.json',
  { eager: true, import: 'default' },
)
const sourceTiers: Record<string, { tiers: Record<Role, Rating> }> = Object.assign(
  {},
  ...Object.values(tierFiles),
)
test('every role keeps the exact source Your List and topic order with canonical full hydration', () => {
  for (const role of ROLES) {
    const topics = chaptersFor(role)
      .map((topic) => {
        const xs = CURRICULA[topic]
          .flatMap((s) => original[s.id] ?? [])
          .sort((a, b) => Number(a.number.replace(/\D/g, '')) - Number(b.number.replace(/\D/g, '')))
        const rated = (x: Question) => sourceTiers[x.number].tiers[role]
        const tier = (x: Question) => (rated(x) === 'never' ? 'other' : rated(x))
        const rank: Record<string, number> = { always: 0, usually: 1, sometimes: 2, other: 3 }
        const expected = [...xs].sort((a, b) => rank[tier(a)] - rank[tier(b)])
        const actual = topicQuestionsFor(role, topic).map((x) => questionById(x.id))
        expect(actual).toEqual(expected)
        for (const x of actual) expect(x).toBe(questionById(x.id))
        return {
          topic,
          always: xs.filter((x) => tier(x) === 'always'),
          usually: xs.filter((x) => tier(x) === 'usually'),
        }
      })
      .filter((t) => t.always.length + t.usually.length)
    expect(
      yourList(role).map((t) => ({
        topic: t.topic,
        always: t.always.map((x) => questionById(x.id)),
        usually: t.usually.map((x) => questionById(x.id)),
      })),
    ).toEqual(topics)
  }
})

test('section, topic, alias and ID lookups preserve canonical references, duplicates and own fallback', () => {
  for (const catalog of [bank, info]) {
    for (const chapter of CHAPTERS) {
      for (const x of catalog.TOPIC_QUESTIONS[chapter]) {
        expect(catalog.questionById(x.id)).toBe(x)
        expect(catalog.questionByNumber(x.number)).toBe(x)
        expect(catalog.questionsIn(x.id.replace(/-\d+$/, ''))).toContain(x)
        expect(catalog.questionsByIds([x.id, 'missing', x.id])).toEqual([x, x])
      }
    }
  }
  const own: Question = {
    id: 'my-local',
    number: 'MY-1',
    lesson: '',
    q: 'Own',
    a: 'Own answer',
    difficulty: 'easy',
  }
  const mocked = vi
    .spyOn(progress, 'ownQuestion')
    .mockImplementation((id) => (id === own.id ? own : undefined))
  try {
    expect(bank.questionsByIds([own.id, 'missing', own.id])).toEqual([own, own])
    expect(info.questionsByIds([own.id, 'missing', own.id])).toEqual([own, own])
  } finally {
    mocked.mockRestore()
  }
  for (const role of ROLES) {
    const fullList = yourList(role)
      .flatMap(listQuestions)
      .map((x) => bank.questionById(x.id))
    for (const [i, x] of fullList.entries())
      expect(fullList.indexOf(bank.questionById(x.id))).toBe(i)
  }
})

type ConceptSource = {
  concepts: { id: string; title: string; lessons: string[] }[]
  tags: Record<string, string[]>
  syllabus?: Record<string, { concept: string; goal: string }[]>
}
const conceptSource = import.meta.glob<ConceptSource>('./concepts/*.json', {
  eager: true,
  import: 'default',
})
test('concept and tag projections preserve every item, borrowed title, goal and first occurrence', () => {
  const entries = Object.entries(conceptSource)
  // Each session's concepts, and apart from them each one's goal, in the same order.
  const syllabus = (x: ConceptSource, pick: 'concept' | 'goal') =>
    Object.fromEntries(
      Object.entries(x.syllabus ?? {}).map(([lesson, items]) => [
        lesson,
        items.map((i) => i[pick]),
      ]),
    )
  const expectedConcepts = Object.fromEntries(
    entries.map(([path, x]) => [
      path.replace(/^.*\/|\.json$/g, ''),
      { concepts: x.concepts, ...(x.syllabus && { syllabus: syllabus(x, 'concept') }) },
    ]),
  )
  expect(Object.keys(projectedConcepts)).toEqual(Object.keys(expectedConcepts))
  expect(projectedConcepts).toEqual(expectedConcepts)
  expect(projectedGoals).toEqual(Object.assign({}, ...entries.map(([, x]) => syllabus(x, 'goal'))))
  // Each question's tags, stored by position, come back as its file lists them.
  const tags: Record<string, string[]> = Object.assign({}, ...entries.map(([, x]) => x.tags))
  expect(Object.keys(tags).sort()).toEqual(
    Object.values(QUESTION_INFO)
      .flat()
      .map((x) => x.number)
      .sort(),
  )
  for (const x of Object.values(QUESTION_INFO).flat()) expect(conceptsOf(x)).toEqual(tags[x.number])
  // The concepts' names are sent once, with the concepts: a tag is only a place among them.
  expect(Object.values(projectedTags).flat(2).every(Number.isInteger)).toBe(true)
  const titles = Object.fromEntries(
    entries.flatMap(([, x]) => x.concepts.map((c) => [c.id, c.title])),
  )
  const syllabi = Object.fromEntries(
    entries.flatMap(([, x]) =>
      Object.entries(x.syllabus ?? {}).map(([lesson, items]) => [
        lesson,
        items.map((i) => ({ id: i.concept, title: titles[i.concept], goal: i.goal })),
      ]),
    ),
  )
  for (const [lesson, items] of Object.entries(syllabi)) {
    expect(syllabusWithGoals(lesson)).toEqual(items)
    expect(syllabusFor(lesson)).toEqual(items.map(({ id, title }) => ({ id, title })))
    // The same list each time, as an effect's dependency needs.
    expect(syllabusWithGoals(lesson)).toBe(syllabusWithGoals(lesson))
  }
  // A link can carry any text as its concept: an object's own property names are no concept.
  expect(conceptItem('constructor')).toBeNull()
  for (const [id, title] of Object.entries(titles))
    expect(conceptItem(id)).toEqual(
      Object.values(syllabi)
        .flat()
        .find((i) => i.id === id) ?? { id, title, goal: `Understand ${title}.` },
    )
})

test('every question has a unique id and one known concept per scored key point', () => {
  const questions = Object.values(original).flat()
  expect(questions).toHaveLength(1852)
  expect(new Set(questions.map((x) => x.id)).size).toBe(questions.length)
  const known = new Set(Object.values(conceptSource).flatMap((x) => x.concepts.map((c) => c.id)))
  const tags: Record<string, string[]> = Object.assign(
    {},
    ...Object.values(conceptSource).map((x) => x.tags),
  )
  for (const x of questions) {
    // "Watch out" points are reminders, not scored, so they carry no concept.
    const scored = (x.keyPoints ?? []).filter((p) => !/^Watch out:/i.test(p))
    expect(tags[x.number]?.length, x.number).toBe(scored.length)
    for (const c of tags[x.number]) expect(known.has(c), `${x.number} ${c}`).toBe(true)
  }
})

test('every merged question moves to a live question, by id and by number', () => {
  const live = Object.values(QUESTIONS).flat()
  const numbers = new Set(live.map((x) => x.number))
  for (const [from, to] of Object.entries(merged.ids)) {
    expect(questionById(from), from).toBeUndefined()
    expect(questionById(to)?.id, from).toBe(to)
  }
  for (const [from, to] of Object.entries(merged.numbers)) {
    expect(numbers.has(from), from).toBe(false)
    // Old links resolve through the kept question's aliases.
    expect(questionByNumber(from)?.number, from).toBe(to)
  }
  // An alias belongs to one question and is never a live number.
  const aliases = live.flatMap((x) => x.aliases ?? [])
  expect(new Set(aliases).size).toBe(aliases.length)
  expect(aliases.filter((n) => numbers.has(n))).toEqual([])
})
