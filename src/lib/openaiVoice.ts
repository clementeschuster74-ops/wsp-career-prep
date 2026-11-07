import { ownerFetch } from './ownerFetch'
import { rms } from './liveVoice'

// OpenAI's voice in the browser, without React (the Coach frame uses it through coachBridge): the
// server's readiness, spoken lines (playLine) and dictation (OpenAIRecognition).
//
// Dictation with OpenAI's transcription (gpt-4o-mini-transcribe, through the workspace gateway's
// /api/voice/transcribe; the key stays there). It stands in for the browser's SpeechRecognition with
// the same interface, so useSpeech and the Coach frame's own dictation (coachBridge) run it
// unchanged: the microphone is recorded (MediaRecorder) and cut at each pause, each piece that held
// speech is transcribed, and its words arrive as one more final result, in order. stop() keeps
// listening for the last piece's words, then ends; abort() drops them. When the server has no
// OpenAI voice, without MediaRecorder, or once a transcription fails in this tab, the browser's own
// recognizer runs behind the same object instead (where there is one).

type Native = new () => {
  continuous: boolean
  interimResults: boolean
  lang: string
  start: () => void
  stop: () => void
  abort: () => void
  onstart: ((e: Event) => void) | null
  onresult: ((e: Event) => void) | null
  onerror: ((e: Event) => void) | null
  onend: ((e: Event) => void) | null
}
// This window's own (the Coach frame replaces only its own window's).
const native = (): Native | undefined =>
  (window as unknown as Record<string, Native | undefined>).SpeechRecognition ??
  (window as unknown as Record<string, Native | undefined>).webkitSpeechRecognition

// Whether the server speaks and transcribes with OpenAI (/api/voice/status), asked once per tab; a
// failed check is asked again next time.
let ready: Promise<boolean> | null = null
export function voiceReady() {
  if (ready) return ready
  const abort = new AbortController()
  const timer = setTimeout(() => abort.abort(), 5000)
  ready = fetch('/api/voice/status', { signal: abort.signal })
    .then((r) => (r.ok ? r.json() : Promise.reject(new Error(`status ${r.status}`))))
    .then((j) => j?.voice === true)
    .catch(() => {
      ready = null
      return false
    })
    .finally(() => clearTimeout(timer))
  return ready
}
// A spoken line that failed: ask again before the next one.
export const recheckVoice = () => {
  ready = null
}

type Result = ArrayLike<{ transcript: string }> & { isFinal: boolean }
const TALKING = 0.05 // the Orb's talking level (liveVoice)
const PAUSE_MS = 800 // a pause this long after speech ends a piece
const PIECE_MS = 60_000 // a piece never runs longer (a noisy room never pauses)
const TOTAL_MS = 120_000 // one dictation, as the gateway's two-minute cap
const TYPES = ['audio/webm;codecs=opus', 'audio/mp4', 'audio/ogg;codecs=opus', 'audio/webm']

export const recordingSupported = () =>
  typeof MediaRecorder !== 'undefined' &&
  typeof AudioContext !== 'undefined' &&
  !!navigator.mediaDevices?.getUserMedia
export const dictationSupported = () => recordingSupported() || !!native()

// After OpenAI fails to transcribe, the tab uses the browser's recognizer for a minute, then tries
// again: one timeout must not turn dictation off (Firefox has no recognizer) until a reload.
let failedUntil = 0
export const transcriptionFailed = () => Date.now() < failedUntil

function base64(bytes: Uint8Array) {
  let text = ''
  for (let i = 0; i < bytes.length; i += 8192)
    text += String.fromCharCode(...bytes.subarray(i, i + 8192))
  return btoa(text)
}

export async function transcribe(audio: Blob, signal?: AbortSignal) {
  const timeout = AbortSignal.timeout(30_000)
  const res = await ownerFetch('/api/voice/transcribe', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ audio: base64(new Uint8Array(await audio.arrayBuffer())) }),
    signal: signal ? AbortSignal.any([signal, timeout]) : timeout,
  })
  const json = await res.json().catch(() => null)
  if (!res.ok || typeof json?.text !== 'string') throw new Error(`transcribe ${res.status}`)
  return json.text.trim()
}

const event = (type: string, fields: object = {}) => Object.assign(new Event(type), fields)

export class OpenAIRecognition extends EventTarget {
  continuous = true
  interimResults = false
  lang = 'en-US'
  onstart: ((e: Event) => void) | null = null
  onresult: ((e: Event & { resultIndex: number; results: Result[] }) => void) | null = null
  onerror: ((e: Event & { error: string }) => void) | null = null
  onend: ((e: Event) => void) | null = null
  private results: Result[] = []
  private stream: MediaStream | null = null
  private context: AudioContext | null = null
  private recorder: MediaRecorder | null = null
  private timer = 0
  private queue: Promise<void> = Promise.resolve()
  private abortion = new AbortController()
  private state: 'idle' | 'starting' | 'recording' | 'stopping' | 'ended' = 'idle'
  private browser: InstanceType<Native> | null = null
  // Pieces that held speech: only these are transcribed (a model invents words for silence).
  private heard = new WeakSet<MediaRecorder>()

  private emit(type: string, fields: object = {}) {
    const e = event(type, fields)
    ;(this[`on${type}` as 'onend'] as ((e: Event) => void) | null)?.(e)
    this.dispatchEvent(e)
  }

  start() {
    if (this.state !== 'idle') return
    this.state = 'starting'
    void (async () => {
      const openai = !transcriptionFailed() && recordingSupported() && (await voiceReady())
      if (this.state !== 'starting') return
      if (openai) return this.open()
      const Browser = native()
      if (!Browser) {
        this.state = 'ended'
        this.emit('error', { error: 'service-not-allowed' })
        return this.emit('end')
      }
      // The browser's recognizer, its events passed on as this object's.
      const browser = (this.browser = new Browser())
      Object.assign(browser, {
        continuous: this.continuous,
        interimResults: this.interimResults,
        lang: this.lang,
      })
      for (const type of ['start', 'result', 'error', 'end'] as const)
        browser[`on${type}`] = (e?: Event) => {
          if (type === 'end') this.state = 'ended'
          const { resultIndex, results, error } = (e ?? {}) as Record<string, unknown>
          this.emit(type, { resultIndex, results, error })
        }
      this.state = 'recording'
      browser.start()
    })()
  }

  // Finish: the words of the piece being spoken still arrive, then `end`.
  stop() {
    if (this.browser) return this.browser.stop()
    if (this.state === 'starting') return this.abort()
    if (this.state !== 'recording') return
    this.state = 'stopping'
    this.cut(true)
  }

  abort() {
    if (this.state === 'ended' || this.state === 'idle') return
    if (this.browser) return this.browser.abort()
    this.abortion.abort()
    this.release()
    this.end()
  }

  private async open() {
    try {
      this.stream = await navigator.mediaDevices.getUserMedia({
        audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true },
      })
    } catch (error) {
      if (this.state !== 'starting') return
      const name = (error as DOMException).name
      this.state = 'ended'
      this.emit('error', {
        error:
          name === 'NotFoundError' || name === 'NotReadableError' ? 'audio-capture' : 'not-allowed',
      })
      return this.emit('end')
    }
    if (this.state !== 'starting') return this.stream.getTracks().forEach((t) => t.stop())
    this.context = new AudioContext()
    void this.context.resume().catch(() => undefined)
    const analyser = this.context.createAnalyser()
    analyser.fftSize = 512
    this.context.createMediaStreamSource(this.stream).connect(analyser)
    const buffer = new Float32Array(512)
    this.state = 'recording'
    this.emit('start')
    const began = Date.now()
    let piece = this.record()
    let spoke = 0
    let lastVoice = 0
    this.timer = window.setInterval(() => {
      if (this.state !== 'recording') return
      const now = Date.now()
      if (rms(analyser, buffer) > TALKING) {
        if (this.recorder) this.heard.add(this.recorder)
        spoke ||= now
        lastVoice = now
      }
      if (now - began > TOTAL_MS) return this.stop()
      if (spoke && (now - lastVoice > PAUSE_MS || now - piece > PIECE_MS)) {
        this.cut(false)
        piece = now
        spoke = 0
      }
    }, 100)
  }

  private record() {
    const type = TYPES.find((t) => MediaRecorder.isTypeSupported?.(t))
    const recorder = new MediaRecorder(this.stream!, type ? { mimeType: type } : undefined)
    const chunks: Blob[] = []
    recorder.ondataavailable = (e) => e.data.size && chunks.push(e.data)
    recorder.onstop = () => {
      if (!this.heard.has(recorder)) return
      const audio = new Blob(chunks, { type: recorder.mimeType })
      this.queue = this.queue.then(() => this.hear(audio))
    }
    recorder.start()
    this.recorder = recorder
    return Date.now()
  }

  // Ends the piece being recorded (its words follow) and starts the next, or, last, ends.
  private cut(last: boolean) {
    const recorder = this.recorder
    if (!last) this.record()
    // Its `stop` queues its words (record); the end goes after them.
    const stopped =
      recorder && recorder.state !== 'inactive'
        ? new Promise((done) => recorder.addEventListener('stop', done, { once: true }))
        : Promise.resolve()
    recorder?.stop()
    if (!last) return
    this.release()
    void stopped.then(
      () =>
        (this.queue = this.queue.then(() => {
          // Nothing said at all, as the browser's recognizer reports it.
          if (!this.results.length && !this.abortion.signal.aborted)
            this.emit('error', { error: 'no-speech' })
          this.end()
        })),
    )
  }

  private async hear(audio: Blob) {
    if (this.abortion.signal.aborted || audio.size < 1000) return
    try {
      const text = await transcribe(audio, this.abortion.signal)
      if (this.abortion.signal.aborted || !text) return
      const result = Object.assign([{ transcript: this.results.length ? ` ${text}` : text }], {
        isFinal: true,
      })
      this.results.push(result)
      this.emit('result', { resultIndex: this.results.length - 1, results: this.results })
    } catch {
      if (this.abortion.signal.aborted) return
      failedUntil = Date.now() + 60_000
      this.abortion.abort()
      this.release()
      this.emit('error', { error: 'transcription' })
      this.end()
    }
  }

  private release() {
    clearInterval(this.timer)
    if (this.recorder?.state === 'recording' && this.abortion.signal.aborted) this.recorder.stop()
    this.stream?.getTracks().forEach((t) => t.stop())
    void this.context?.close().catch(() => undefined)
    this.stream = this.context = null
  }

  private end() {
    if (this.state === 'ended') return
    this.state = 'ended'
    this.emit('end')
  }
}

// One line in the app's voice. `done` says how it went: played, held back by the browser (no
// recent tap), stopped, or failed (the server has no voice, or the call failed: the caller falls
// back to the browser's voice). Also the Coach frame's read-aloud (coachBridge).
export type LinePlayback = 'played' | 'blocked' | 'stopped' | 'failed'
export function playLine(text: string) {
  const abort = new AbortController()
  let audio: HTMLAudioElement | undefined
  const stopped = new Promise<'stopped'>((resolve) =>
    abort.signal.addEventListener('abort', () => resolve('stopped'), { once: true }),
  )
  const done = (async (): Promise<LinePlayback> => {
    let url = ''
    try {
      if (!(await Promise.race([voiceReady(), stopped]))) return 'failed'
      if (abort.signal.aborted) return 'stopped'
      const timeout = new AbortController()
      const timer = setTimeout(() => timeout.abort(), 25_000)
      const res = await ownerFetch('/api/voice', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ text }),
        signal: AbortSignal.any([abort.signal, timeout.signal]),
      }).finally(() => clearTimeout(timer))
      if (!res.ok) throw new Error(`voice ${res.status}`)
      url = URL.createObjectURL(await res.blob())
      if (abort.signal.aborted) return 'stopped'
      const player = (audio = new Audio(url))
      const ended = new Promise<LinePlayback>((resolve) => {
        player.onended = () => resolve('played')
        player.onerror = () => resolve('failed')
      })
      try {
        await player.play()
      } catch {
        return abort.signal.aborted ? 'stopped' : 'blocked'
      }
      return await Promise.race([ended, stopped])
    } catch {
      if (abort.signal.aborted) return 'stopped'
      recheckVoice() // network, server: ask again before the next line
      return 'failed'
    } finally {
      if (url) URL.revokeObjectURL(url)
    }
  })()
  return {
    done,
    stop: () => {
      abort.abort()
      audio?.pause()
    },
  }
}
