import { ownerFetch } from './ownerFetch'
// GPT-Live voice over WebRTC (https://developers.openai.com/api/docs/guides/voice-webrtc?api=live).
// The workspace gateway exchanges the SDP offer (/coach-api/live/session) and answers delegated
// turns, so no key reaches the browser. GPT-Live only listens and speaks; DeepSeek answers. In
// chat the gateway answers with the Coach's path (/coach-api/live/delegate); in a study session,
// mock interview or the Resume Builder's Coach the screen's own `delegate` runs the same turn as a
// typed message, so spoken and typed turns are one saved conversation.
// Framework-agnostic (the Resume Builder bundles it without React, resume-builder/voice.mjs);
// useLiveVoice (below) is the React binding, orbState/level drive the Orb.
import { useEffect, useLayoutEffect, useState, useSyncExternalStore } from 'react'
import type { OrbState } from '@/lib/orb'

export type LiveVoiceStatus =
  'idle' | 'connecting' | 'listening' | 'speaking' | 'thinking' | 'closing' | 'ended' | 'error'
export type LiveVoiceErrorCode = 'microphone' | 'not-configured' | 'busy' | 'network' | 'provider'
export type LiveVoiceEndReason = 'user' | 'idle' | 'limit' | 'hidden' | 'replaced'
export interface LiveTurn {
  role: 'user' | 'assistant'
  text: string
}
export interface LiveVoiceSnapshot {
  status: LiveVoiceStatus
  muted: boolean
  transcript: readonly LiveTurn[]
  error: { code: LiveVoiceErrorCode; message: string } | null
  // A heads-up for the status line, e.g. shortly before the hard session cap.
  notice: string | null
  endReason: LiveVoiceEndReason | null
  // From session.closed: the confirmed billed seconds and why the session ended. Null until
  // confirmed; usageSeconds holds the latest session.usage.updated value meanwhile.
  usageSeconds: number | null
  closeReason: string | null
}
export type LiveVoiceMode = 'chat' | 'study' | 'mock' | 'resume'
type Delegate = (said: string) => Promise<string>
export interface LiveVoiceOptions {
  base?: string
  mode?: LiveVoiceMode
  maxSeconds?: number
  idleSeconds?: number
  // A ready microphone stream (tests); otherwise getUserMedia is asked on start().
  stream?: MediaStream
}

// The gateway's codes. A missing, rejected or used-up key all mean voice can't run on this server.
type ServerError = Exclude<LiveVoiceErrorCode, 'microphone'>
const SERVER_ERRORS: Record<string, ServerError> = {
  VOICE_NOT_CONFIGURED: 'not-configured',
  VOICE_ACCESS: 'not-configured',
  VOICE_QUOTA: 'not-configured',
  VOICE_BUSY: 'busy',
  VOICE_NETWORK: 'network',
}
// What students read; the server's own messages are for the operator (they name env vars).
export const VOICE_UNAVAILABLE = "Voice isn't available right now. You can keep typing."
const SERVER_MESSAGES: Record<ServerError, string> = {
  'not-configured': VOICE_UNAVAILABLE,
  busy: 'Voice is busy right now. Try again in a few minutes.',
  network: "Couldn't reach voice. Check your connection and try again.",
  provider: "Voice couldn't start. Try again, or keep typing.",
}
// Briefly cache unavailable status across the tab; a transient outage must not disable voice forever.
let unavailableUntil = 0
export const voiceUnavailable = () => Date.now() < unavailableUntil
// Sized for a full mock interview: a 60-minute interview that runs long is never cut off, but a
// forgotten session still ends. Candidates pause to think, and muting keeps the session alive.
export const MAX_SESSION_SECONDS = 75 * 60
export const IDLE_SECONDS = 5 * 60
const HEADS_UP_SECONDS = 2 * 60
const SPEAKING_LEVEL = 0.02
const TALKING_LEVEL = 0.05

class VoiceFailure extends Error {
  readonly code: LiveVoiceErrorCode
  constructor(code: LiveVoiceErrorCode, message: string) {
    super(message)
    this.code = code
  }
}

let current: LiveVoice | null = null // one live session per tab

export const orbState = (status: LiveVoiceStatus): OrbState =>
  status === 'speaking' ? 'speaking' : status === 'listening' ? 'listening' : 'thinking'

// A transcript turn as shown: without the speech tags GPT-Live writes ("[breath]", "[laughs]").
export const shown = (text: string) =>
  text
    .replace(/\[[a-z ]+\]/gi, ' ')
    .replace(/\s+/g, ' ')
    .trim()

export function appendDelta(turns: readonly LiveTurn[], role: LiveTurn['role'], delta: string) {
  const last = turns.at(-1)
  return last?.role === role
    ? [...turns.slice(0, -1), { role, text: last.text + delta }]
    : [...turns, { role, text: delta }]
}

export function rms(analyser: AnalyserNode | null, buffer: Float32Array<ArrayBuffer>) {
  if (!analyser) return 0
  analyser.getFloatTimeDomainData(buffer)
  let sum = 0
  for (const sample of buffer) sum += sample * sample
  return Math.min(1, Math.sqrt(sum / buffer.length) * 4)
}

export class LiveVoice {
  private snap: LiveVoiceSnapshot = {
    status: 'idle',
    muted: false,
    transcript: [],
    error: null,
    notice: null,
    endReason: null,
    usageSeconds: null,
    closeReason: null,
  }
  private listeners = new Set<() => void>()
  private peer: RTCPeerConnection | null = null
  private channel: RTCDataChannel | null = null
  private mic: MediaStream | null = null
  private audio: HTMLAudioElement | null = null
  private context: AudioContext | null = null
  private input: AnalyserNode | null = null
  private output: AnalyserNode | null = null
  private buffer = new Float32Array(512)
  private ticker = 0
  private starts = 0
  private requests = new Set<AbortController>()
  private closeTimer = 0
  private startedAt = 0
  private lastActivity = 0
  private speakingUntil = 0
  private pending = 0
  private heardUpTo = 0
  private queue: Promise<void> = Promise.resolve()
  private opening = ''
  private inputLevel = 0
  private outputLevel = 0
  private readonly options: LiveVoiceOptions
  // Study, mock and resume: answers what the candidate said (or typed) through the screen's typed path and
  // resolves to what the coach says next. Without it (chat) the gateway answers.
  private delegate?: Delegate
  private readonly base: string
  private readonly maxMs: number
  private readonly idleMs: number

  constructor(options: LiveVoiceOptions = {}) {
    this.options = options
    this.base = options.base ?? '/coach-api/live'
    this.maxMs = (options.maxSeconds ?? MAX_SESSION_SECONDS) * 1000
    this.idleMs = (options.idleSeconds ?? IDLE_SECONDS) * 1000
  }

  setDelegate(delegate?: Delegate) {
    this.delegate = delegate
  }

  subscribe = (listener: () => void) => {
    this.listeners.add(listener)
    return () => this.listeners.delete(listener)
  }
  getSnapshot = () => this.snap

  // 0–1 for the Orb: the microphone while listening, the assistant's audio while speaking.
  level() {
    if (this.snap.status === 'speaking') return this.outputLevel
    return this.snap.status === 'listening' && !this.snap.muted ? this.inputLevel : 0
  }

  private set(patch: Partial<LiveVoiceSnapshot>) {
    this.snap = { ...this.snap, ...patch }
    this.listeners.forEach((listener) => listener())
  }

  private get live() {
    return ['listening', 'speaking', 'thinking'].includes(this.snap.status)
  }

  // `opening`: a line to say first (the question on the table), once the session starts.
  async start(opening = '') {
    if (this.live || this.snap.status === 'connecting' || this.snap.status === 'closing') return
    if (current && current !== this) current.end('replaced')
    // oxlint-disable-next-line typescript/no-this-alias -- the tab-wide one-session registry
    current = this
    this.opening = opening.trim()
    this.heardUpTo = 0
    const start = ++this.starts
    this.set({
      status: 'connecting',
      muted: false,
      transcript: [],
      error: null,
      notice: null,
      endReason: null,
      usageSeconds: null,
      closeReason: null,
    })
    try {
      const mic =
        this.options.stream ??
        (await navigator.mediaDevices.getUserMedia({ audio: true }).catch(() => {
          throw new VoiceFailure(
            'microphone',
            'Microphone access is needed for voice. Allow it in the browser and try again.',
          )
        }))
      // While the browser asked for the microphone, the session may have ended or been restarted
      // (never start a session nobody is in), or the mic muted (the new track starts muted).
      if (start !== this.starts || this.getSnapshot().status !== 'connecting')
        return mic.getTracks().forEach((track) => track.stop())
      this.mic = mic
      mic.getAudioTracks().forEach((track) => (track.enabled = !this.snap.muted))
      this.context = new AudioContext()
      this.input = this.analyse(this.mic)
      const peer = (this.peer = new RTCPeerConnection())
      this.audio = new Audio()
      this.audio.autoplay = true
      peer.addEventListener('track', ({ track }) => {
        if (this.peer !== peer || !this.audio) return
        const stream = new MediaStream([track])
        this.audio!.srcObject = stream
        void this.audio!.play().catch(() => undefined)
        this.output = this.analyse(stream)
      })
      peer.addEventListener('connectionstatechange', () => {
        if (peer.connectionState === 'failed' && this.peer === peer)
          this.fail(new VoiceFailure('network', 'The voice connection dropped. Try again.'))
      })
      for (const track of this.mic.getAudioTracks()) peer.addTrack(track, this.mic)
      // The event channel must exist before the offer.
      const channel = (this.channel = peer.createDataChannel('oai-events'))
      channel.addEventListener('message', ({ data }) => {
        if (this.channel !== channel || typeof data !== 'string' || data.length > 65_536) return
        try {
          this.onEvent(JSON.parse(data))
        } catch {
          /* Ignore malformed transport events. */
        }
      })
      channel.addEventListener('close', () => {
        if (this.channel === channel && this.snap.status !== 'ended') this.finish()
      })
      await peer.setLocalDescription(await peer.createOffer())
      const gathering = new AbortController()
      this.requests.add(gathering)
      try {
        await iceGathered(peer, gathering.signal)
      } finally {
        this.requests.delete(gathering)
      }
      if (start !== this.starts) return
      const { response, result } = await this.request('/session', {
        sdp: peer.localDescription?.sdp,
        mode: this.options.mode ?? 'chat',
      }).catch(() => {
        throw new VoiceFailure('network', SERVER_MESSAGES.network)
      })
      if (!response.ok) {
        // 404: no workspace gateway behind this page.
        const code: ServerError =
          response.status === 404
            ? 'not-configured'
            : typeof result?.error?.code === 'string' &&
                Object.hasOwn(SERVER_ERRORS, result.error.code)
              ? SERVER_ERRORS[result.error.code]
              : 'provider'
        throw new VoiceFailure(code, SERVER_MESSAGES[code])
      }
      if (this.peer !== peer) return // ended while connecting
      // This HTTP request started the session: never send session.start.
      const sdp = result?.transport?.sdp
      if (typeof sdp !== 'string' || !sdp.trim() || sdp.length > 60_000)
        throw new VoiceFailure('provider', SERVER_MESSAGES.provider)
      await peer.setRemoteDescription({ type: 'answer', sdp })
    } catch (error) {
      if (start !== this.starts) return
      this.fail(
        error instanceof VoiceFailure
          ? error
          : new VoiceFailure('provider', SERVER_MESSAGES.provider),
      )
    }
  }

  setMuted(muted: boolean) {
    this.mic?.getAudioTracks().forEach((track) => (track.enabled = !muted))
    this.set({ muted })
  }

  // Typed text while voice is on: with client delegation it goes straight to our backend, and
  // the answer comes back as speakable commentary (live-delegation guide, "Accept typed input").
  sendText(text: string) {
    const typed = text.trim().slice(0, 1500)
    if (!typed || !this.live) return
    this.set({ transcript: [...this.snap.transcript, { role: 'user', text: typed }] })
    this.send('session.thinking.append', {
      delegation_id: null,
      content: `The candidate typed: ${typed}`,
    })
    this.heardUpTo = this.snap.transcript.length
    void this.answer(null, typed)
  }

  // Graceful close: send session.close and keep everything open until session.closed.
  // `now` releases at once (pagehide cannot wait for the final event).
  end(reason: LiveVoiceEndReason = 'user', now = false) {
    if (this.snap.status === 'ended' || this.snap.status === 'error' || this.snap.status === 'idle')
      return
    this.set({ endReason: reason })
    if (!this.live) return this.finish()
    this.set({ status: 'closing' })
    this.send('session.close')
    if (now) return this.finish()
    this.closeTimer = window.setTimeout(() => this.finish(), 15_000)
  }

  private analyse(stream: MediaStream) {
    const analyser = this.context!.createAnalyser()
    analyser.fftSize = 512
    this.context!.createMediaStreamSource(stream).connect(analyser)
    return analyser
  }

  private send(type: string, fields: Record<string, unknown> = {}) {
    if (this.channel?.readyState !== 'open') return
    this.channel.send(JSON.stringify({ type, event_id: `wsp_${crypto.randomUUID()}`, ...fields }))
  }

  private onEvent(event: Record<string, any>) {
    if (!event || typeof event !== 'object' || Array.isArray(event)) return
    const seconds = event.usage?.seconds
    const validSeconds = typeof seconds === 'number' && Number.isFinite(seconds) && seconds >= 0
    switch (event.type) {
      case 'session.started':
        if (this.ticker) return
        this.startedAt = this.lastActivity = Date.now()
        this.ticker = window.setInterval(() => this.tick(), 100)
        this.set({ status: 'listening' })
        if (this.opening)
          this.send('session.commentary.append', { delegation_id: null, content: this.opening })
        break
      case 'session.input_transcript.delta':
      case 'session.output_transcript.delta':
        if (typeof event.delta !== 'string' || event.delta.length > 16_000) return
        this.lastActivity = Date.now()
        this.set({
          transcript: appendDelta(
            this.snap.transcript,
            event.type.includes('input') ? 'user' : 'assistant',
            event.delta,
          ),
        })
        break
      case 'session.delegation.created':
        if (
          typeof event.delegation?.id !== 'string' ||
          !event.delegation.id ||
          event.delegation.id.length > 200
        )
          return
        void this.answer(event.delegation.id)
        break
      case 'session.usage.updated':
        if (validSeconds) this.set({ usageSeconds: seconds })
        break
      case 'session.closed':
        this.set({
          usageSeconds: validSeconds ? seconds : null,
          closeReason:
            typeof event.reason === 'string' && event.reason.length <= 200 ? event.reason : null,
        })
        this.finish()
        break
      case 'error':
        // Provider diagnostics are not learner content and may contain request details.
        break
    }
  }

  // Answer one delegated (or typed) turn and return it as commentary. Turns run one at a time, in
  // order, so a conversation's state is never raced.
  private answer(delegationId: string | null, typed?: string) {
    const generation = this.starts
    this.pending++
    this.lastActivity = Date.now()
    if (this.live) this.set({ status: 'thinking' })
    // Study and mock take what was said now, before later words or typing can join it.
    const said = this.delegate ? (typed ?? this.heard()) : ''
    const run = async () => {
      if (generation !== this.starts) return
      let content = "I couldn't reach the coach just now. Please try again."
      try {
        content = (await (this.delegate ? this.relay(said) : this.ask())) || content
      } catch {
        // Keep the honest failure line.
      }
      if (generation !== this.starts) return
      this.pending--
      this.lastActivity = Date.now()
      this.send('session.commentary.append', { delegation_id: delegationId, content })
    }
    this.queue = this.queue.then(run)
    return this.queue
  }

  // Chat: the gateway answers from the transcript with the Coach's DeepSeek path.
  private async ask() {
    const generation = this.starts
    const studentContext = await window.wspCoachContext?.().catch(() => undefined)
    if (generation !== this.starts) return ''
    const { response, result } = await this.request('/delegate', {
      transcript: this.snap.transcript.slice(-40),
      studentContext,
    })
    return response.ok && typeof result?.content === 'string' && result.content.length <= 65_536
      ? result.content
      : ''
  }

  private async request(path: string, body: unknown) {
    const abort = new AbortController()
    this.requests.add(abort)
    const timer = setTimeout(() => abort.abort(), 30_000)
    try {
      const response = await ownerFetch(`${this.base}${path}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
        signal: abort.signal,
      })
      const result = await response.json().catch(() => null)
      if (abort.signal.aborted) throw new DOMException('Aborted', 'AbortError')
      return { response, result }
    } finally {
      clearTimeout(timer)
      this.requests.delete(abort)
    }
  }

  // Study and mock: what the candidate said since the last turn.
  private heard() {
    const turns = this.snap.transcript
    const said = turns
      .slice(this.heardUpTo)
      .filter((turn) => turn.role === 'user')
      .map((turn) => turn.text.trim())
      .join(' ')
      .trim()
    this.heardUpTo = turns.length
    return said
  }

  // ...goes to the screen's own turn, whose reply is what voice says.
  private async relay(said: string) {
    if (!said) return "I didn't catch that. Could you say it again?"
    return (await this.delegate!(said)).slice(0, 1800)
  }

  private tick() {
    const now = Date.now()
    this.inputLevel = rms(this.input, this.buffer)
    this.outputLevel = rms(this.output, this.buffer)
    if (this.outputLevel > SPEAKING_LEVEL) this.speakingUntil = now + 400
    const speaking = now < this.speakingUntil
    if (speaking || this.pending || (!this.snap.muted && this.inputLevel > TALKING_LEVEL))
      this.lastActivity = now
    if (now - this.startedAt > this.maxMs) return this.end('limit')
    if (!this.snap.notice && now - this.startedAt > this.maxMs - HEADS_UP_SECONDS * 1000)
      this.set({ notice: 'About 2 minutes left in this voice session' })
    if (now - this.lastActivity > this.idleMs) return this.end('idle')
    const status = speaking ? 'speaking' : this.pending ? 'thinking' : 'listening'
    if (this.live && status !== this.snap.status) this.set({ status })
  }

  private fail(error: VoiceFailure) {
    if (this.snap.status === 'ended') return
    if (error.code === 'not-configured') unavailableUntil = Date.now() + 60_000
    this.release()
    this.set({ status: 'error', error: { code: error.code, message: error.message } })
  }

  private finish() {
    this.release()
    this.set({ status: 'ended' })
  }

  private release() {
    this.starts++
    for (const request of this.requests) request.abort()
    this.requests.clear()
    this.queue = Promise.resolve()
    clearInterval(this.ticker)
    this.ticker = 0
    clearTimeout(this.closeTimer)
    this.mic?.getTracks().forEach((track) => track.stop())
    const channel = this.channel,
      peer = this.peer
    this.channel = null
    this.peer = null
    channel?.close()
    peer?.close()
    void this.context?.close().catch(() => undefined)
    if (this.audio) this.audio.srcObject = null
    this.peer =
      this.channel =
      this.mic =
      this.audio =
      this.context =
      this.input =
      this.output =
        null
    this.pending = 0
    this.inputLevel = this.outputLevel = 0
    if (current === this) current = null
  }
}

function iceGathered(peer: RTCPeerConnection, signal: AbortSignal) {
  return new Promise<void>((resolve, reject) => {
    const cleanup = () => {
      clearTimeout(timeout)
      peer.removeEventListener('icegatheringstatechange', check)
      signal.removeEventListener('abort', cancel)
    }
    const cancel = () => {
      cleanup()
      reject(new VoiceFailure('network', 'Voice could not connect. Try again.'))
    }
    const check = () => {
      if (peer.iceGatheringState !== 'complete') return
      cleanup()
      resolve()
    }
    const timeout = setTimeout(cancel, 10_000)
    peer.addEventListener('icegatheringstatechange', check)
    signal.addEventListener('abort', cancel, { once: true })
    if (signal.aborted) cancel()
    else check()
  })
}

// Leaving or hiding the page ends the tab's session.
if (typeof window !== 'undefined') {
  window.addEventListener('pagehide', () => current?.end('hidden', true))
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'hidden') current?.end('hidden')
  })
}

// `delegate` may change every render; the session always calls the latest one.
export function useLiveVoice(options: LiveVoiceOptions & { delegate?: Delegate } = {}) {
  const [voice] = useState(() => new LiveVoice(options))
  useLayoutEffect(() => {
    voice.setDelegate(options.delegate)
  })
  const snapshot = useSyncExternalStore(voice.subscribe, voice.getSnapshot)
  useEffect(() => () => voice.end(), [voice])
  return { voice, snapshot }
}

// GPT-Live voice in an AI Coach composer (chat, study, mock): the props AIComposer takes, plus the
// engine for the screen's voice view. Mute is mic-only; typing while voice is on goes through
// `send`; the status line carries what the orb can't: connecting, the time notice, any error
// (including "not set up", after which typing still works).
export function useLiveComposer(mode: LiveVoiceMode, delegate?: (said: string) => Promise<string>) {
  const { voice, snapshot } = useLiveVoice({ mode, delegate })
  const { status, muted, error, notice } = snapshot
  const voiceActive = ['connecting', 'listening', 'speaking', 'thinking', 'closing'].includes(
    status,
  )
  return {
    voice,
    snapshot,
    voiceActive,
    // Off without WebRTC, or once the server has said voice can't run here (AIComposer says so).
    voiceReady: typeof RTCPeerConnection !== 'undefined' && !voiceUnavailable(),
    voiceMicOff: voiceActive && muted,
    // `opening`: the line on the table, said first.
    start: (opening = '') => void voice.start(opening),
    onMuteVoice: () => voice.setMuted(!muted),
    onEndVoice: () => voice.end(),
    send: (text: string) => voice.sendText(text),
    status:
      error?.message ??
      notice ??
      (status === 'connecting'
        ? 'Connecting voice…'
        : status === 'closing'
          ? 'Ending voice…'
          : null),
  }
}
