import { expect, test } from 'vitest'
import { lastQuestion } from './session.js'

test('a reply’s closing question is its last sentence, when it is long enough to matter', () => {
  expect(lastQuestion('Good. So what drives the change in net working capital here?  ')).toBe(
    'so what drives the change in net working capital here',
  )
  expect(lastQuestion('Right! Why? And how does depreciation flow through all three?')).toBe(
    'and how does depreciation flow through all three',
  )
  expect(lastQuestion('Does that make sense?')).toBeNull()
  expect(lastQuestion('What does EBITDA leave out of the picture? It is a proxy.')).toBeNull()
  expect(lastQuestion('Really??')).toBeNull()
  expect(lastQuestion('')).toBeNull()
})

test('a long turn with no sentence end is checked in linear time', () => {
  // The largest history a request may carry: about 64 turns of 16,000 characters.
  const turns = Array.from({ length: 64 }, () => 'a'.repeat(16_000))
  const start = performance.now()
  for (const turn of turns) lastQuestion(turn)
  for (const turn of turns) lastQuestion(`${turn}?`)
  expect(performance.now() - start).toBeLessThan(200)
})
