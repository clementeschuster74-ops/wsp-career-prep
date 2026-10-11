import {
  appendDelta,
  IDLE_SECONDS,
  LiveVoice,
  MAX_SESSION_SECONDS,
  orbState,
  shown,
} from './liveVoice'

test('transcript deltas group into turns by speaker', () => {
  let turns = appendDelta([], 'user', 'What is')
  turns = appendDelta(turns, 'user', ' WACC?')
  turns = appendDelta(turns, 'assistant', 'It is')
  expect(turns).toEqual([
    { role: 'user', text: 'What is WACC?' },
    { role: 'assistant', text: 'It is' },
  ])
})

test('speech tags are left out of what is shown', () => {
  expect(shown(' [breath] Okay. How does $100 of debt [laughs] flow?')).toBe(
    'Okay. How does $100 of debt flow?',
  )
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

describe('delegate modes', () => {
  const opened = (options?: ConstructorParameters<typeof LiveVoice>[0], opening = '') => {
    const voice = new LiveVoice(options)
    const sent: Record<string, unknown>[] = []
    voice['send'] = (type: string, fields: Record<string, unknown> = {}) =>
      void sent.push({ type, ...fields })
    voice['opening'] = opening
    voice['onEvent']({ type: 'session.started' })
    const said = () => sent.filter((e) => e.type === 'session.commentary.append')
    return { voice, said }
  }
  afterEach(() => vi.unstubAllGlobals())

  test('chat: the gateway answers from the transcript with the Coach path', async () => {
    const fetch = vi.fn(async (_url: string, _init: RequestInit) => ({
      json: async () => ({ content: 'WACC is the blend.' }),
    }))
    vi.stubGlobal('fetch', fetch)
    const { voice, said } = opened({ mode: 'chat' })
    voice['onEvent']({ type: 'session.input_transcript.delta', delta: 'What is WACC?' })
    await voice['answer']('del_1')
    expect(fetch.mock.calls[0][0]).toBe('/coach-api/live/delegate')
    expect(JSON.parse(fetch.mock.calls[0][1].body as string)).toEqual({
      transcript: [{ role: 'user', text: 'What is WACC?' }],
      // The student's progress goes along, as with typed Coach turns.
      studentContext: expect.stringContaining('"weakSpots"'),
    })
    expect(said()).toEqual([
      expect.objectContaining({ delegation_id: 'del_1', content: 'WACC is the blend.' }),
    ])
    voice.end('user', true)
  })

  for (const mode of ['study', 'mock'] as const) {
    test(`${mode}: each turn runs the screen's own turn, once and in order, never the gateway`, async () => {
      const fetch = vi.fn()
      vi.stubGlobal('fetch', fetch)
      const { voice, said } = opened({ mode })
      const turns: string[] = []
      voice.setDelegate(async (text) => {
        turns.push(text)
        return `Reply to ${text}`
      })
      voice['onEvent']({ type: 'session.input_transcript.delta', delta: 'First answer' })
      void voice['answer']('del_1')
      voice.sendText('Typed second')
      await voice['queue']
      voice['onEvent']({ type: 'session.output_transcript.delta', delta: 'Reply to First answer' })
      voice['onEvent']({ type: 'session.input_transcript.delta', delta: 'Third, spoken' })
      await voice['answer']('del_2')
      expect(turns).toEqual(['First answer', 'Typed second', 'Third, spoken'])
      expect(said().map((e) => [e.delegation_id, e.content])).toEqual([
        ['del_1', 'Reply to First answer'],
        [null, 'Reply to Typed second'],
        ['del_2', 'Reply to Third, spoken'],
      ])
      // Nothing new heard: an honest re-ask, and the screen's turn doesn't run
      await voice['answer']('del_3')
      expect(turns).toHaveLength(3)
      expect(said().at(-1)?.content).toMatch(/didn't catch that/)
      expect(fetch).not.toHaveBeenCalled()
      voice.end('user', true)
    })
  }

  test('a failed turn is said honestly', async () => {
    const { voice, said } = opened({ mode: 'study' })
    voice.setDelegate(async () => {
      throw new Error('offline')
    })
    voice.sendText('Hello?')
    await voice['queue']
    expect(said()[0].content).toMatch(/couldn't reach the coach/)
    voice.end('user', true)
  })

  test('the opening line is said once the session starts', () => {
    const { voice, said } = opened({ mode: 'mock' }, 'Walk me through a DCF.')
    expect(said()).toEqual([
      expect.objectContaining({ delegation_id: null, content: 'Walk me through a DCF.' }),
    ])
    voice.end('user', true)
  })
})

describe('the microphone prompt', () => {
  const prompted = () => {
    let grant!: (stream: MediaStream) => void
    const track = { enabled: true, stopped: false, stop: () => void (track.stopped = true) }
    const stream = { getTracks: () => [track], getAudioTracks: () => [track] }
    vi.stubGlobal('navigator', {
      mediaDevices: { getUserMedia: () => new Promise((resolve) => (grant = resolve)) },
    })
    vi.stubGlobal('fetch', vi.fn())
    return { track, grant: () => grant(stream as unknown as MediaStream) }
  }
  afterEach(() => vi.unstubAllGlobals())

  test('ending while the browser asks releases the mic and never starts a session', async () => {
    const { track, grant } = prompted()
    const voice = new LiveVoice()
    const starting = voice.start()
    voice.end()
    grant()
    await starting
    expect(track.stopped).toBe(true)
    expect(fetch).not.toHaveBeenCalled()
    expect(voice.getSnapshot().status).toBe('ended')
  })

  test('muting while the browser asks starts the new track muted', async () => {
    const { track, grant } = prompted()
    vi.stubGlobal('AudioContext', undefined) // stops the start right after the mic is taken
    const voice = new LiveVoice()
    const starting = voice.start()
    voice.setMuted(true)
    grant()
    await starting
    expect(track.enabled).toBe(false)
  })
})
