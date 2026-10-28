import { outOf10, qualityOf, scoreAnswer, scoreFromAI, scorePoint } from './drill'
import { questionByNumber } from './questions'

const acc5 = questionByNumber('ACC-5')!

test('a key point is covered when the answer uses most of its main terms', () => {
  const point = 'Depreciation lowers net income but isn’t a cash outflow'
  expect(scorePoint(point, 'Depreciation lowers net income, but there is no cash outflow')).toBe(
    'hit',
  )
  expect(scorePoint(point, 'It reduces net income')).toBe('partial')
  expect(scorePoint(point, 'Because of accounting rules')).toBe('missed')
})

test('a full answer reads as strong; a thin one as partial; a non-answer as a non-answer', () => {
  const full = scoreAnswer(
    acc5,
    'Depreciation lowers net income but is not a cash outflow. The cash went out earlier as capex ' +
      'in investing. Its only cash effect is the tax shield: D&A times the tax rate.',
  )
  expect(full.verdict).toBe('ready')
  expect(qualityOf(full, 'x')).toBe('strong')
  const thin = scoreAnswer(acc5, 'Depreciation lowers net income but is not a cash outflow.')
  expect(qualityOf(thin, 'Depreciation lowers net income')).toBe('partial')
  expect(qualityOf(scoreAnswer(acc5, 'idk'), 'idk')).toBe('non_answer')
})

test('short non-answers count as stuck; real attempts, even unsure ones, do not', async () => {
  const { isStuck } = await import('./drill')
  for (const t of ["I don't know", 'idk', 'no idea', 'Pass', "I'm stuck", 'not sure'])
    expect(isStuck(t)).toBe(true)
  for (const t of [
    "I'm not sure, but I think it's because depreciation is non-cash and gets added back",
    'It reduces net income',
  ])
    expect(isStuck(t)).toBe(false)
})

test('drills pick any wording at random, never the one asked last', async () => {
  const { pickWording } = await import('./drill')
  const all = [acc5.q, ...(acc5.variants ?? [])]
  expect(all.length).toBeGreaterThan(1)
  const seen = new Set<string>()
  for (let i = 0; i < 400; i++) seen.add(pickWording(acc5))
  // Every wording comes up, the main one included
  expect([...seen].sort()).toEqual([...all].sort())
  for (let i = 0; i < 100; i++) expect(pickWording(acc5, [], acc5.q)).not.toBe(acc5.q)
})

test('Nailed It takes every key point and a delivery pass; a delivery fail tops out at 9', () => {
  const all: ('hit' | 'missed')[] = ['hit', 'hit', 'hit', 'hit']
  expect(outOf10(all)).toBe(10)
  expect(outOf10(all, false, 'pass')).toBe(10)
  expect(outOf10(all, false, 'fail')).toBe(9)
  // Delivery only matters at the top, and being taught still caps it at 4
  expect(outOf10(['hit', 'hit', 'missed', 'missed'], false, 'fail')).toBe(5)
  expect(outOf10(all, true, 'pass')).toBe(4)
})

test("the AI's delivery read comes through, and a complete answer built badly isn't ready", () => {
  const x = questionByNumber('ACC-1')!
  const must = x.keyPoints!.filter((p) => !/^Watch out/.test(p))
  const ai = {
    results: must.map(() => 'hit' as const),
    notes: must.map(() => ''),
    fell_into_trap: false,
  }
  const score = scoreFromAI(x, {
    ...ai,
    delivery: 'fail',
    delivery_note: 'Lead with what each statement shows, then how they connect.',
  })!
  expect(score.delivery).toEqual({
    result: 'fail',
    note: 'Lead with what each statement shows, then how they connect.',
  })
  expect(score.verdict).toBe('almost')
  // Without a delivery read (rules scoring, older replies) nothing is added or capped
  const plain = scoreFromAI(x, ai)!
  expect(plain).not.toHaveProperty('delivery')
  expect(plain.verdict).toBe('ready')
  expect(scoreAnswer(x, 'anything')).not.toHaveProperty('delivery')
})

test('hints come from the framework, or the first two key points without one', async () => {
  const { hintsFor } = await import('./drill')
  expect(hintsFor({ framework: ['Net income.', 'Add back D&A', 'Working capital'] })).toEqual([
    'Build it in 3 steps. Start with: Net income.',
    'Next step: Add back D&A.',
  ])
  expect(
    hintsFor({ keyPoints: ['Watch out: not cash', 'It is non-cash.', 'Tax shield', 'Third'] }),
  ).toEqual(['Make sure you cover this: It is non-cash.', 'And this: Tax shield.'])
  expect(hintsFor({})).toEqual([])
})

test('a hint caps the score at Almost There; "hint" in words asks for one', async () => {
  const { markHinted, wantsHint } = await import('./drill')
  expect(outOf10(['hit', 'hit'], false, undefined, true)).toBe(9)
  expect(outOf10(['hit', 'missed'], false, undefined, true)).toBe(5)
  expect(markHinted(scoreAnswer(acc5, 'x')).hinted).toBe(true)
  const full = scoreAnswer(
    acc5,
    'Depreciation lowers net income but is not a cash outflow. The cash went out earlier as capex ' +
      'in investing. Its only cash effect is the tax shield: D&A times the tax rate.',
  )
  expect(markHinted(full).verdict).toBe('almost')
  for (const t of ['hint', 'Hint?', 'can I get a hint', 'give me a hint please', 'any hints'])
    expect(wantsHint(t)).toBe(true)
  expect(wantsHint('the hint is in the tax shield')).toBe(false)
})
