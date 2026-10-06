import { qualityOf, scoreAnswer, scorePoint } from './drill'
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
