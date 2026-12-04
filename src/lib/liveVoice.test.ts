import { act, renderHook } from '@testing-library/react'
import {
  appendDelta,
  endNote,
  IDLE_SECONDS,
  LEFT_PAGE,
  LiveVoice,
  MAX_SESSION_SECONDS,
  orbState,
  shown,
  useLiveComposer,
  useLiveVoice,
} from './liveVoice'
// Installs window.wspCoachContext, which a voice answer reads; in the app it loads with App.tsx.
import './coachBridge'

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

test('an ending the student did not choose is explained; their own End is not', () => {
  const ended = (endReason: Parameters<typeof endNote>[0]['endReason']) =>
    endNote({ status: 'ended', endReason })
  expect(ended('idle')).toMatch(/5 minutes of quiet/)
  expect(ended('limit')).toMatch(/75-minute limit/)
  expect(ended('hidden')).toBe(LEFT_PAGE)
  expect(ended(null)).toMatch(/session ended/)
  expect(ended('user')).toBeNull()
  expect(endNote({ status: 'listening', endReason: null })).toBeNull()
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
    expect(voice.getSnapshot()).toMatchObject({ status: 'closing', endReason: 'limit' })
    vi.advanceTimersByTime(15_000)
    expect(voice.getSnapshot()).toMatchObject({ status: 'ended', endReason: 'limit' })
  })

  test('thinking pauses are allowed; 5 idle minutes end the session', () => {
    const voice = started()
    vi.advanceTimersByTime(4 * 60_000)
    expect(voice.getSnapshot().status).toBe('listening')
    vi.advanceTimersByTime(IDLE_SECONDS * 1000 - 4 * 60_000 + 200)
    // A graceful close: the timer ticking on doesn't cut its 15 seconds short.
    expect(voice.getSnapshot()).toMatchObject({ status: 'closing', endReason: 'idle' })
    vi.advanceTimersByTime(14_000)
    expect(voice.getSnapshot().status).toBe('closing')
    vi.advanceTimersByTime(1_000)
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
      ok: true,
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
      studentContext: expect.stringContaining('"weakConcepts"'),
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

describe('transport guards and cleanup', () => {
  afterEach(() => {
    vi.useRealTimers()
    vi.unstubAllGlobals()
  })
  test('malformed events cannot mutate transcript, usage, or trigger a delegation', () => {
    const voice = new LiveVoice()
    const answer = vi.spyOn(voice as unknown as { answer: (id: string) => Promise<void> }, 'answer')
    for (const event of [
      null,
      [],
      { type: 'session.input_transcript.delta', delta: {} },
      { type: 'session.delegation.created' },
      { type: 'session.usage.updated', usage: { seconds: 'bad' } },
    ]) {
      expect(() => voice['onEvent'](event as never)).not.toThrow()
    }
    expect(voice.getSnapshot()).toMatchObject({ transcript: [], usageSeconds: null })
    expect(answer).not.toHaveBeenCalled()
    voice.end('user', true)
  })
  test('an old delegated reply cannot speak into a later session or make pending negative', async () => {
    const voice = new LiveVoice()
    const send = vi.spyOn(
      voice as unknown as { send: (type: string, fields?: Record<string, unknown>) => void },
      'send',
    )
    voice['onEvent']({ type: 'session.started' })
    let done!: (text: string) => void
    voice.setDelegate(
      () =>
        new Promise((resolve) => {
          done = resolve
        }),
    )
    voice.sendText('Synthetic')
    await Promise.resolve()
    voice.end('user', true)
    const before = send.mock.calls.length
    done('Late response')
    await voice['queue']
    expect(send.mock.calls).toHaveLength(before)
    expect(voice['pending']).toBe(0)
  })
  test('gateway delegate rejects error responses and is bounded and cancelled when ended', async () => {
    const voice = new LiveVoice()
    voice['onEvent']({ type: 'session.started' })
    vi.stubGlobal('fetch', async () => ({
      ok: false,
      json: async () => ({ content: 'Do not read' }),
    }))
    expect(await voice['ask']()).toBe('')
    vi.useFakeTimers()
    let signal!: AbortSignal
    vi.stubGlobal(
      'fetch',
      (_: string, init: RequestInit) =>
        new Promise((_, reject) => {
          signal = init.signal!
          signal.addEventListener('abort', () => reject(new DOMException('Aborted', 'AbortError')))
        }),
    )
    const pending = voice['ask']().catch(() => '')
    await vi.advanceTimersByTimeAsync(30_000)
    expect(await pending).toBe('')
    expect(signal.aborted).toBe(true)
    const cancelled = voice['ask']().catch(() => '')
    await Promise.resolve()
    await Promise.resolve()
    voice.end('user', true)
    expect(await cancelled).toBe('')
    expect(signal.aborted).toBe(true)
  })
})

describe('session startup transport', () => {
  afterEach(() => vi.unstubAllGlobals())
  const prepared = () => {
    const stop = vi.fn()
    const stream = {
      getTracks: () => [{ stop }],
      getAudioTracks: () => [],
    } as unknown as MediaStream
    const remote = vi.fn()
    vi.stubGlobal(
      'AudioContext',
      class {
        close = async () => {}
        resume = async () => {}
        createMediaStreamSource = () => ({ connect: () => {} })
        createAnalyser = () => ({ fftSize: 0 })
      },
    )
    vi.stubGlobal(
      'Audio',
      class {
        autoplay = false
      },
    )
    vi.stubGlobal(
      'RTCPeerConnection',
      class {
        iceGatheringState = 'complete'
        localDescription = { sdp: 'synthetic-offer' }
        addEventListener() {}
        removeEventListener() {}
        addTrack() {}
        close() {}
        createDataChannel = () => ({ addEventListener() {}, close() {} })
        createOffer = async () => ({ sdp: 'synthetic-offer' })
        setLocalDescription = async () => {}
        setRemoteDescription = remote
      },
    )
    return { voice: new LiveVoice({ stream }), stop, remote }
  }
  test('malformed SDP fails closed and frees microphone resources', async () => {
    const { voice, stop, remote } = prepared()
    vi.stubGlobal('fetch', async () => ({
      ok: true,
      json: async () => ({ transport: { sdp: {} } }),
    }))
    await voice.start()
    expect(remote).not.toHaveBeenCalled()
    expect(stop).toHaveBeenCalled()
    expect(voice.getSnapshot().status).toBe('error')
  })
  test('a malformed server error code cannot select an inherited property', async () => {
    const { voice } = prepared()
    vi.stubGlobal('fetch', async () => ({
      ok: false,
      status: 503,
      json: async () => ({ error: { code: 'constructor' } }),
    }))
    await voice.start()
    expect(voice.getSnapshot().error).toEqual({
      code: 'provider',
      message: "Voice couldn't start. Try again, or keep typing.",
    })
  })
  test('ending a pending session aborts its HTTP request and ignores a late SDP', async () => {
    const { voice, remote } = prepared()
    let finish!: (value: unknown) => void
    let signal!: AbortSignal
    vi.stubGlobal('fetch', (_: unknown, init: RequestInit) => {
      signal = init.signal!
      return new Promise((resolve) => {
        finish = resolve
      })
    })
    const pending = voice.start()
    await vi.waitFor(() => expect(finish).toBeTypeOf('function'))
    voice.end('user', true)
    expect(signal.aborted).toBe(true)
    finish({ ok: true, json: async () => ({ transport: { sdp: 'synthetic-answer' } }) })
    await pending
    expect(remote).not.toHaveBeenCalled()
    expect(voice.getSnapshot().status).toBe('ended')
  })
})

// The voice polish: what students hear and see between and during turns, and how a dead
// connection or a dead delegate ends.
describe('a live session', () => {
  beforeEach(() => vi.useFakeTimers())
  afterEach(() => {
    vi.useRealTimers()
    vi.unstubAllGlobals()
  })
  const open = (options?: ConstructorParameters<typeof LiveVoice>[0], opening = '') => {
    const voice = new LiveVoice({ idleSeconds: 99_999, ...options })
    const sent: Record<string, unknown>[] = []
    voice['send'] = (type: string, fields: Record<string, unknown> = {}) =>
      void sent.push({ type, ...fields })
    voice['opening'] = opening
    voice['onEvent']({ type: 'session.started' })
    // The assistant's audio level, as the analyser would report it
    const audio = { level: 0 }
    voice['output'] = {
      getFloatTimeDomainData: (buffer: Float32Array) => buffer.fill(audio.level / 4),
    } as unknown as AnalyserNode
    const said = () => sent.filter((e) => e.type === 'session.commentary.append')
    return { voice, sent, said, audio }
  }

  test('the status stays Thinking from the reply until the coach starts talking', async () => {
    const { voice, audio } = open({ mode: 'study' })
    voice.setDelegate(async () => 'Reply')
    voice['onEvent']({ type: 'session.input_transcript.delta', delta: 'hi' })
    await voice['answer']('d1')
    vi.advanceTimersByTime(200)
    expect(voice.getSnapshot().status).toBe('thinking')
    audio.level = 0.3
    vi.advanceTimersByTime(100)
    expect(voice.getSnapshot().status).toBe('speaking')
  })

  test('a reply whose audio never comes does not hold Thinking past 3 seconds', async () => {
    const { voice } = open({ mode: 'study' })
    voice.setDelegate(async () => 'Reply')
    voice['onEvent']({ type: 'session.input_transcript.delta', delta: 'hi' })
    await voice['answer']('d1')
    vi.advanceTimersByTime(2800)
    expect(voice.getSnapshot().status).toBe('thinking')
    vi.advanceTimersByTime(400)
    expect(voice.getSnapshot().status).toBe('listening')
  })

  test('the opening line shows Thinking until it is spoken', () => {
    const { voice } = open({ mode: 'mock' }, 'Walk me through a DCF.')
    vi.advanceTimersByTime(300)
    expect(voice.getSnapshot().status).toBe('thinking')
  })

  test('a pause inside the coach speech does not flip to Listening', () => {
    const { voice, audio } = open()
    audio.level = 0.3
    vi.advanceTimersByTime(200)
    expect(voice.getSnapshot().status).toBe('speaking')
    audio.level = 0
    vi.advanceTimersByTime(1000)
    expect(voice.getSnapshot().status).toBe('speaking')
    audio.level = 0.3
    vi.advanceTimersByTime(200)
    audio.level = 0
    vi.advanceTimersByTime(1400)
    expect(voice.getSnapshot().status).toBe('listening')
  })

  test('a quiet tail below the speaking level does not end speaking', () => {
    const { voice, audio } = open()
    audio.level = 0.3
    vi.advanceTimersByTime(200)
    audio.level = 0.012
    vi.advanceTimersByTime(3000)
    expect(voice.getSnapshot().status).toBe('speaking')
  })

  test('words added to a turn already answered still reach the next turn', async () => {
    const { voice, said } = open({ mode: 'study' })
    const seen: string[] = []
    voice.setDelegate(async (text) => (seen.push(text), `Reply ${seen.length}`))
    voice['onEvent']({ type: 'session.input_transcript.delta', delta: 'First part.' })
    void voice['answer']('d1')
    voice['onEvent']({ type: 'session.input_transcript.delta', delta: ' And a second part.' })
    await voice['answer']('d2')
    expect(seen).toEqual(['First part.', 'And a second part.'])
    expect(said().map((e) => e.content)).toEqual(['Reply 1', 'Reply 2'])
  })

  test('a delegate that never answers says the honest line after 30 seconds, and the next turn runs', async () => {
    const { voice, said } = open({ mode: 'study' })
    voice.setDelegate(() => new Promise(() => {}))
    voice['onEvent']({ type: 'session.input_transcript.delta', delta: 'hi' })
    void voice['answer']('d1')
    await vi.advanceTimersByTimeAsync(29_000)
    expect(voice.getSnapshot().status).toBe('thinking')
    await vi.advanceTimersByTimeAsync(1500)
    expect(said().map((e) => e.content)).toEqual([
      expect.stringMatching(/couldn't reach the coach/),
    ])
    voice.setDelegate(async (text) => `Reply to ${text}`)
    voice['onEvent']({ type: 'session.input_transcript.delta', delta: ' Are you there?' })
    await voice['answer']('d2')
    expect(said().at(-1)?.content).toBe('Reply to Are you there?')
  })

  test('muting counts as activity: a muted hour is not idle, 5 silent unmuted minutes are', () => {
    const { voice } = open({ idleSeconds: IDLE_SECONDS })
    voice.setMuted(true)
    vi.advanceTimersByTime(8 * 60_000)
    expect(voice.getSnapshot().status).toBe('listening')
    voice.setMuted(false)
    vi.advanceTimersByTime(IDLE_SECONDS * 1000 + 500)
    expect(voice.getSnapshot()).toMatchObject({ status: 'closing', endReason: 'idle' })
  })

  test('unmounting releases the microphone at once', () => {
    const stop = vi.fn()
    const { result, unmount } = renderHook(() => useLiveVoice())
    const voice = result.current.voice
    voice['mic'] = { getTracks: () => [{ stop }] } as unknown as MediaStream
    voice['onEvent']({ type: 'session.started' })
    unmount()
    expect(stop).toHaveBeenCalled()
    expect(voice.getSnapshot().status).toBe('ended')
  })

  test('leaving the page is said in the composer status, where the voice button starts it again', () => {
    const { result } = renderHook(() => useLiveComposer('chat'))
    const voice = result.current.voice
    act(() => voice['onEvent']({ type: 'session.started' }))
    expect(result.current.status).toBeNull()
    act(() => voice.end('hidden', true))
    expect(result.current.voiceActive).toBe(false)
    expect(result.current.status).toBe('Voice ended because you left the page.')
    act(() => voice.end('hidden', true)) // already ended: nothing changes
    expect(result.current.status).toBe('Voice ended because you left the page.')
  })

  test('a session ended by the student, or by unmounting, shows no leave-the-page line', () => {
    const { result } = renderHook(() => useLiveComposer('chat'))
    act(() => result.current.voice['onEvent']({ type: 'session.started' }))
    act(() => result.current.voice.end('user', true))
    expect(result.current.status).toBeNull()
  })
})

describe('a connection that goes quiet', () => {
  beforeEach(() => vi.useFakeTimers())
  afterEach(() => {
    vi.useRealTimers()
    vi.unstubAllGlobals()
  })
  // A peer, a channel and an audio element whose events the test fires
  const wired = (play: () => Promise<void> = async () => {}) => {
    const peerEvents: Record<string, (event?: unknown) => void> = {}
    const channelEvents: Record<string, (event?: unknown) => void> = {}
    const peer = { connectionState: 'new' }
    const audioPlay = vi.fn(play)
    const resume = vi.fn(async () => {})
    const mic = { getTracks: () => [{ stop() {} }], getAudioTracks: () => [] }
    vi.stubGlobal(
      'AudioContext',
      class {
        state = 'suspended'
        close = async () => {}
        resume = resume
        createMediaStreamSource = () => ({ connect: () => {} })
        createAnalyser = () => ({ fftSize: 0, getFloatTimeDomainData() {} })
      },
    )
    vi.stubGlobal(
      'Audio',
      class {
        autoplay = false
        srcObject: unknown = null
        play = audioPlay
      },
    )
    vi.stubGlobal('MediaStream', class {})
    vi.stubGlobal(
      'RTCPeerConnection',
      class {
        iceGatheringState = 'complete'
        localDescription = { sdp: 'offer' }
        constructor() {
          Object.assign(this, peer)
          Object.defineProperty(this, 'connectionState', { get: () => peer.connectionState })
        }
        addEventListener(type: string, listener: (event?: unknown) => void) {
          peerEvents[type] = listener
        }
        removeEventListener() {}
        addTrack() {}
        close() {}
        createDataChannel = () => ({
          addEventListener: (type: string, listener: (event?: unknown) => void) => {
            channelEvents[type] = listener
          },
          close() {},
        })
        createOffer = async () => ({ sdp: 'offer' })
        setLocalDescription = async () => {}
        setRemoteDescription = async () => {}
      },
    )
    vi.stubGlobal('fetch', async () => ({
      ok: true,
      json: async () => ({ transport: { sdp: 'answer' } }),
    }))
    const voice = new LiveVoice({ stream: mic as unknown as MediaStream })
    return {
      voice,
      peer,
      peerEvents,
      channelEvents,
      audioPlay,
      resume,
      started: () => voice['onEvent']({ type: 'session.started' }),
    }
  }

  test('a dropped connection that stays down for 5 seconds is a network error, not a silent end', async () => {
    const { voice, peer, peerEvents, started } = wired()
    await voice.start()
    started()
    peer.connectionState = 'disconnected'
    peerEvents.connectionstatechange()
    await vi.advanceTimersByTimeAsync(4000)
    expect(voice.getSnapshot().status).toBe('listening')
    await vi.advanceTimersByTimeAsync(1500)
    expect(voice.getSnapshot()).toMatchObject({ status: 'error', error: { code: 'network' } })
  })

  test('a connection that comes back within 5 seconds carries on', async () => {
    const { voice, peer, peerEvents, started } = wired()
    await voice.start()
    started()
    peer.connectionState = 'disconnected'
    peerEvents.connectionstatechange()
    await vi.advanceTimersByTimeAsync(3000)
    peer.connectionState = 'connected'
    peerEvents.connectionstatechange()
    await vi.advanceTimersByTimeAsync(10_000)
    expect(voice.getSnapshot().status).toBe('listening')
  })

  test('the event channel closing under a live session is a network error', async () => {
    const { voice, channelEvents, started } = wired()
    await voice.start()
    started()
    channelEvents.close()
    expect(voice.getSnapshot()).toMatchObject({ status: 'error', error: { code: 'network' } })
  })

  test('a session that never starts is a network error after 15 seconds', async () => {
    const { voice } = wired()
    await voice.start()
    await vi.advanceTimersByTimeAsync(14_000)
    expect(voice.getSnapshot().status).toBe('connecting')
    await vi.advanceTimersByTimeAsync(1500)
    expect(voice.getSnapshot()).toMatchObject({ status: 'error', error: { code: 'network' } })
  })

  test('a session that starts in time is not timed out', async () => {
    const { voice, started } = wired()
    await voice.start()
    await vi.advanceTimersByTimeAsync(5000)
    started()
    await vi.advanceTimersByTimeAsync(20_000)
    expect(voice.getSnapshot().status).toBe('listening')
  })

  test('the microphone asks for echo cancellation, noise suppression and gain control', async () => {
    const getUserMedia = vi.fn(async () => ({ getTracks: () => [], getAudioTracks: () => [] }))
    vi.stubGlobal('navigator', { mediaDevices: { getUserMedia } })
    wired()
    vi.stubGlobal('fetch', vi.fn())
    const voice = new LiveVoice()
    await voice.start()
    expect(getUserMedia).toHaveBeenCalledWith({
      audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true },
    })
  })

  test('a suspended audio context is resumed when voice starts (iPhone)', async () => {
    const { voice, resume } = wired()
    await voice.start()
    expect(resume).toHaveBeenCalled()
  })

  test('blocked playback says so, and the next tap plays it', async () => {
    let allowed = false
    const { voice, peerEvents, audioPlay, started } = wired(() =>
      allowed ? Promise.resolve() : Promise.reject(new DOMException('blocked', 'NotAllowedError')),
    )
    await voice.start()
    started()
    peerEvents.track({ track: {} })
    await vi.advanceTimersByTimeAsync(0)
    expect(voice.getSnapshot().error).toMatchObject({ code: 'audio' })
    expect(voice.getSnapshot().status).toBe('listening')
    allowed = true
    document.dispatchEvent(new Event('click'))
    await vi.advanceTimersByTimeAsync(0)
    expect(audioPlay).toHaveBeenCalledTimes(2)
    expect(voice.getSnapshot().error).toBeNull()
  })
})
