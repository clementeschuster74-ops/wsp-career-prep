import { appendDelta, orbState } from './liveVoice'

test('transcript deltas group into turns by speaker', () => {
  let turns = appendDelta([], 'user', 'What is')
  turns = appendDelta(turns, 'user', ' WACC?')
  turns = appendDelta(turns, 'assistant', 'It is')
  expect(turns).toEqual([
    { role: 'user', text: 'What is WACC?' },
    { role: 'assistant', text: 'It is' },
  ])
})

test('voice status maps onto the Orb', () => {
  expect(orbState('speaking')).toBe('speaking')
  expect(orbState('listening')).toBe('listening')
  expect(orbState('thinking')).toBe('thinking')
  expect(orbState('connecting')).toBe('thinking')
})
