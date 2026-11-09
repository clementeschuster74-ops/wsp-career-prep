import { LEARNER_WAIT_MS, withLearner } from './withLearner'

// A learner chunk that never arrives (a stalled download).
vi.mock('@/data/learner', () => new Promise(() => {}))

test('a request goes without the student model when it takes too long to load', async () => {
  vi.useFakeTimers()
  try {
    const sent = withLearner({ kind: 'attempt' })
    await vi.advanceTimersByTimeAsync(LEARNER_WAIT_MS)
    expect(await sent).toEqual({ kind: 'attempt' })
  } finally {
    vi.useRealTimers()
  }
})
