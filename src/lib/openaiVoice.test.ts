// OpenAI dictation in the recognizer's shape, with a fake microphone, recorder and server.
let level = 0
const transcribed: string[] = []
class FakeRecorder extends EventTarget {
  static isTypeSupported = (type: string) => type.startsWith('audio/webm')
  state = 'inactive'
  mimeType = 'audio/webm'
  ondataavailable: ((e: { data: Blob }) => void) | null = null
  onstop: (() => void) | null = null
  start() {
    this.state = 'recording'
  }
  stop() {
    if (this.state === 'inactive') return
    this.state = 'inactive'
    this.ondataavailable?.({ data: new Blob([new Uint8Array(2000)]) })
    this.onstop?.()
    this.dispatchEvent(new Event('stop'))
  }
}
class FakeContext {
  resume = async () => {}
  close = async () => {}
  createAnalyser = () => ({
    fftSize: 0,
    getFloatTimeDomainData: (b: Float32Array) => b.fill(level),
  })
  createMediaStreamSource = () => ({ connect: () => {} })
}

beforeEach(() => {
  vi.resetModules()
  vi.useFakeTimers()
  level = 0
  transcribed.length = 0
  vi.stubGlobal('MediaRecorder', FakeRecorder)
  vi.stubGlobal('AudioContext', FakeContext)
  Object.defineProperty(navigator, 'mediaDevices', {
    configurable: true,
    value: { getUserMedia: async () => ({ getTracks: () => [{ stop: () => {} }] }) },
  })
  vi.stubGlobal('fetch', async (url: string) =>
    url === '/api/voice/status'
      ? { ok: true, json: async () => ({ voice: true }) }
      : (transcribed.push(url), { ok: true, json: async () => ({ text: ' Net income ' }) }),
  )
})
afterEach(() => {
  vi.useRealTimers()
  vi.unstubAllGlobals()
})

const listen = async () => {
  const { OpenAIRecognition } = await import('./openaiVoice')
  const r = new OpenAIRecognition()
  const events: string[] = []
  r.onresult = (e) =>
    events.push(`result:${Array.from(e.results, (x) => x[0].transcript).join('')}`)
  r.onerror = (e) => events.push(`error:${e.error}`)
  r.onend = () => events.push('end')
  r.start()
  await vi.advanceTimersByTimeAsync(50)
  return { r, events }
}

test('each pause sends what was said, in order; silence is never sent; stop waits for the last words', async () => {
  const { r, events } = await listen()
  level = 0.5 // talking
  await vi.advanceTimersByTimeAsync(600)
  level = 0 // a pause cuts the piece, and its words arrive while the mic stays open
  await vi.advanceTimersByTimeAsync(1000)
  expect(events).toEqual(['result:Net income'])
  await vi.advanceTimersByTimeAsync(3000) // a long quiet: nothing more sent
  expect(transcribed).toHaveLength(1)
  level = 0.5
  await vi.advanceTimersByTimeAsync(300)
  r.stop() // mid-sentence: the last piece is transcribed, then it ends
  await vi.advanceTimersByTimeAsync(50)
  expect(events).toEqual(['result:Net income', 'result:Net income Net income', 'end'])
  expect(transcribed).toEqual(['/api/voice/transcribe', '/api/voice/transcribe'])
})

test('nothing said is reported as no speech; a failed transcription says so and the tab falls back', async () => {
  const quiet = await listen()
  quiet.r.stop()
  await vi.advanceTimersByTimeAsync(50)
  expect(quiet.events).toEqual(['error:no-speech', 'end'])
  vi.stubGlobal('fetch', async (url: string) =>
    url === '/api/voice/status' ? { ok: true, json: async () => ({ voice: true }) } : { ok: false },
  )
  const { OpenAIRecognition, transcriptionFailed } = await import('./openaiVoice')
  const r = new OpenAIRecognition()
  const events: string[] = []
  r.onerror = (e) => events.push(`error:${e.error}`)
  r.onend = () => events.push('end')
  r.start()
  await vi.advanceTimersByTimeAsync(50)
  level = 0.5
  await vi.advanceTimersByTimeAsync(300)
  r.stop()
  await vi.advanceTimersByTimeAsync(50)
  expect(events).toEqual(['error:transcription', 'end'])
  expect(transcriptionFailed()).toBe(true)
})
