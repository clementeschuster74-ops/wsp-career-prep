import {
  CONCEPTS,
  conceptShift,
  conceptsOf,
  conceptsUnderstood,
  focusAreas,
  questionsFor,
} from './focus'
import type { PointResult } from './drill'
import type { DrillRecord } from './progress'
import { questionByNumber } from './questions'
import { syllabusFor } from './syllabus'

// A drill result where every point is a hit except those testing `miss`.
let clock = 1
const drill = (number: string, miss?: string, opts: { helped?: boolean } = {}) => {
  const x = questionByNumber(number)!
  const points: PointResult[] = conceptsOf(x).map((c) => (c === miss ? 'missed' : 'hit'))
  const verdict = points.every((p) => p === 'hit') && !opts.helped ? 'ready' : 'almost'
  return { id: x.id, attempt: { at: clock++, verdict, points, ...opts } as const }
}
const history = (...ds: ReturnType<typeof drill>[]) => {
  const drills: Record<string, DrillRecord> = {}
  for (const { id, attempt } of ds) {
    const was = drills[id]
    drills[id] = {
      verdict: attempt.verdict,
      at: attempt.at,
      attempts: [...(was?.attempts ?? []), attempt],
    }
  }
  return drills
}

test('one miss is a question to practice; the same concept missed in two questions is weak', () => {
  const once = focusAreas(history(drill('ACC-5', 'depreciation-tax-shield')), {})
  expect(once.concepts).toEqual([])
  expect(once.questions.map((p) => p.question.number)).toEqual(['ACC-5'])
  // The practice row says why it's there and where to learn what it missed
  expect(once.questions[0].why).toBe('You covered 2 of 3 key points.')
  expect(once.questions[0].learn?.concept).toBe('depreciation-tax-shield')

  const twice = focusAreas(
    history(drill('ACC-5', 'depreciation-tax-shield'), drill('ACC-6', 'depreciation-tax-shield')),
    {},
  )
  expect(twice.concepts.map((c) => c.concept.title)).toEqual(["Depreciation's tax shield"])
  expect(twice.concepts[0].missedIn.map((x) => x.number)).toEqual(['ACC-6', 'ACC-5'])
  // Questions that fell short because of the weak concept show under it, not as practice
  expect(twice.questions).toEqual([])
})

test('needing to be taught makes a concept weak; two hits in a row clear it', () => {
  const taught = history(drill('ACC-5', undefined, { helped: true }))
  expect(focusAreas(taught, {}).concepts.length).toBeGreaterThan(0)

  const cleared = history(
    drill('ACC-5', 'depreciation-tax-shield'),
    drill('ACC-6', 'depreciation-tax-shield'),
    drill('ACC-4'),
    drill('ACC-5'),
  )
  expect(focusAreas(cleared, {}).concepts).toEqual([])
})

test('a question you add stays until you drill it Interview-ready', () => {
  const x = questionByNumber('ACC-7')!
  const added = focusAreas({}, { [x.id]: 100 })
  expect(added.questions).toMatchObject([{ source: 'you' }])
  const passed = history(drill('ACC-7'))
  passed[x.id].at = 200
  expect(focusAreas(passed, { [x.id]: 100 }).questions).toEqual([])
})

test('study sessions feed in: shaky makes a concept weak; understood after misses means test it', () => {
  const shaky = focusAreas(
    {},
    {},
    {
      'acc-fs-3': { 'depreciation-tax-shield': { status: 'shaky', at: 50 } },
    },
  )
  expect(shaky.concepts.map((c) => [c.concept.id, c.shaky])).toEqual([
    ['depreciation-tax-shield', true],
  ])

  const misses = history(
    drill('ACC-5', 'depreciation-tax-shield'),
    drill('ACC-6', 'depreciation-tax-shield'),
  )
  const learned = focusAreas(
    misses,
    {},
    {
      'acc-fs-3': { 'depreciation-tax-shield': { status: 'understood', at: 10_000 } },
    },
  )
  // Still listed until a drill proves it, but marked as learned
  expect(learned.concepts[0]).toMatchObject({ learned: true, shaky: false })
})

test("a topic's concepts count as understood from a study session or from clean drills", () => {
  const syllabus = syllabusFor('acc-fs-1').map((i) => i.id)
  expect(conceptsUnderstood('acc-fs-1', {}, {})).toEqual({ understood: 0, total: syllabus.length })

  // Understood in the session's quick check
  const studied = { 'acc-fs-1': { [syllabus[0]]: { status: 'understood' as const, at: clock++ } } }
  expect(conceptsUnderstood('acc-fs-1', {}, studied).understood).toBe(1)

  // A clean answer covers the concepts it tests that this topic teaches
  const tested = conceptsOf(questionByNumber('ACC-1')!).filter((c) => syllabus.includes(c))
  expect(tested.length).toBeGreaterThan(1)
  expect(conceptsUnderstood('acc-fs-1', history(drill('ACC-1')), {}).understood).toBe(
    new Set(tested).size,
  )
  // A miss leaves that concept out
  expect(conceptsUnderstood('acc-fs-1', history(drill('ACC-1', tested[0])), {}).understood).toBe(
    new Set(tested).size - 1,
  )
})

test('a concept is understood by its latest evidence: a hit or a study session, until a later setback', () => {
  const syllabus = syllabusFor('acc-fs-1').map((i) => i.id)
  // A concept this topic teaches, and drills that score only it (everything else missed), so the
  // count is about it alone
  const concept = syllabus.find((c) => questionsFor(c).length >= 1)!
  const [q] = questionsFor(concept)
  const only = (result: PointResult = 'hit', helped = false, from?: string) => ({
    id: q.id,
    attempt: {
      at: clock++,
      verdict: 'almost' as const,
      points: conceptsOf(q).map((c): PointResult => (c === concept ? result : 'missed')),
      helped,
      ...(from ? { from } : {}),
    },
  })
  const study = (status: 'understood' | 'shaky') => ({
    'acc-fs-1': { [concept]: { status, at: clock++ } },
  })
  const count = (drills: Record<string, DrillRecord>, sessions = {}) =>
    conceptsUnderstood('acc-fs-1', drills, sessions).understood

  // One hit in one question, or a study session, is enough
  expect(count(history(only()))).toBe(1)
  expect(count({}, study('understood'))).toBe(1)
  // A partial answer isn't
  expect(count(history(only('partial')))).toBe(0)
  // A later miss, partial, or needing it taught takes it back off
  expect(count(history(only(), only('missed')))).toBe(0)
  expect(count(history(only(), only('partial')))).toBe(0)
  expect(count(history(only(), only('hit', true)))).toBe(0)
  // The latest evidence wins: studied after a miss counts; shaky in a session after a hit doesn't
  expect(count(history(only('missed')), study('understood'))).toBe(1)
  expect(count(history(only()), study('shaky'))).toBe(0)
  // ...and so does a single drill hit after a shaky check, or after an earlier miss
  const shaky = study('shaky')
  expect(count(history(only()), shaky)).toBe(1)
  expect(count(history(only('missed'), only()))).toBe(1)
  // An attempt moved from a merged question gives no evidence
  expect(count(history(only('hit', false, 'acc-statements-999')))).toBe(0)
  expect(count(history(only(), only('missed', false, 'acc-statements-999')))).toBe(1)
})

test("an attempt moved from a merged question counts for its score, not for the kept one's concepts", () => {
  const miss = (number: string) => drill(number, 'depreciation-tax-shield')
  const moved = (d: ReturnType<typeof drill>) => ({
    ...d,
    attempt: { ...d.attempt, from: 'acc-statements-999' },
  })
  // Two misses would make the concept weak; one of them moved from a merged question doesn't.
  const both = focusAreas(history(miss('ACC-5'), moved(miss('ACC-6'))), {})
  expect(both.concepts).toEqual([])
  expect(both.questions.map((p) => p.question.number)).toEqual(['ACC-6', 'ACC-5'])
})

test('conceptShift names the first concept whose standing a drill changed, else nothing', () => {
  const x = questionByNumber('ACC-1')!
  const [concept] = conceptsOf(x)
  const drillOf = (result: PointResult): Record<string, DrillRecord> => ({
    [x.id]: {
      verdict: result === 'hit' ? 'ready' : 'almost',
      at: 1,
      asked: [],
      attempts: [
        {
          at: 1,
          verdict: result === 'hit' ? 'ready' : 'almost',
          points: conceptsOf(x).map(() => result),
        },
      ],
    } as DrillRecord,
  })
  expect(conceptShift(x, {}, {})).toBeNull()
  expect(conceptShift(x, drillOf('missed'), drillOf('missed'))).toBeNull()
  expect(conceptShift(x, drillOf('missed'), drillOf('hit'))).toContain('needs work, now solid')
  expect(conceptShift(x, {}, drillOf('hit'))).toContain(`first drill, now solid`)
  expect(CONCEPTS[concept]).toBeDefined()
})
