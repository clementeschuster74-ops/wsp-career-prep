import { appendDelta, IDLE_SECONDS, LiveVoice, MAX_SESSION_SECONDS, orbState } from './liveVoice'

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

describe('session limits', () => {
  beforeEach(() => vi.useFakeTimers())
  afterEach(() => vi.useRealTimers())
  const started = (options?: ConstructorParameters<typeof LiveVoice>[0]) => {
    const voice = new LiveVoice(options)
    voice['onEvent']({ type: 'session.started' })
    return voice
  }

  test('a 60-minute interview runs on; a heads-up comes 2 minutes before the 75-minute cap', () => {
    const voice = started({ idleSeconds: 2 * MAX_SESSION_SECONDS })
    vi.advanceTimersByTime(60 * 60_000)
    expect(voice.getSnapshot()).toMatchObject({ status: 'listening', notice: null })
    vi.advanceTimersByTime(13 * 60_000 + 1000)
    expect(voice.getSnapshot().notice).toBe('About 2 minutes left in this voice session')
    vi.advanceTimersByTime(2 * 60_000)
    expect(voice.getSnapshot()).toMatchObject({ status: 'ended', endReason: 'limit' })
  })

  test('thinking pauses are allowed; 5 idle minutes end the session', () => {
    const voice = started()
    vi.advanceTimersByTime(4 * 60_000)
    expect(voice.getSnapshot().status).toBe('listening')
    vi.advanceTimersByTime(IDLE_SECONDS * 1000)
    expect(voice.getSnapshot()).toMatchObject({ status: 'ended', endReason: 'idle' })
  })
})
