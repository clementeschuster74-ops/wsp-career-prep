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
export type LiveVoiceErrorCode =
  'microphone' | 'not-configured' | 'busy' | 'network' | 'provider' | 'audio'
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
type ServerError = Exclude<LiveVoiceErrorCode, 'microphone' | 'audio'>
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
// forgotten session still ends. Candidates pause to think, and muting keeps the session alive
// (muted time counts as activity; only silence with the mic open runs the idle clock down).
export const MAX_SESSION_SECONDS = 75 * 60
export const IDLE_SECONDS = 5 * 60
const HEADS_UP_SECONDS = 2 * 60
const SPEAKING_LEVEL = 0.02
// Once speaking, a quieter tail (a soft word ending, a breath) still holds it...
const HOLDING_LEVEL = SPEAKING_LEVEL / 2
// ...and so does a pause between sentences, so the status doesn't flicker to Listening.
const SPEAKING_HOLD_MS = 1200
// A reply is on its way to the speaker: Thinking holds this long, or until the audio starts.
const AUDIO_WAIT_MS = 3000
const TALKING_LEVEL = 0.05
// A delegate (the screen's own turn) that never answers must not wedge the conversation.
const DELEGATE_MS = 30_000
// A dropped connection gets this long to come back; a session that never starts, this long.
const DROPPED_MS = 5000
const START_MS = 15_000
const AUDIO_BLOCKED = 'Your browser is holding back the coach’s sound. Tap anywhere to turn it on.'
export const LEFT_PAGE = 'Voice ended because you left the page.'
// Why voice ended, when the student didn't end it: said once it has, so it never just vanishes.
export function endNote({ status, endReason }: Pick<LiveVoiceSnapshot, 'status' | 'endReason'>) {
  if (status !== 'ended') return null
  if (endReason === 'hidden') return LEFT_PAGE
  if (endReason === 'idle') return 'Voice ended after 5 minutes of quiet. Start it again any time.'
  if (endReason === 'limit')
    return 'Voice ended at its 75-minute limit. Start it again to keep going.'
  // Closed by the provider, not by us.
  if (endReason === null) return 'The voice session ended. Start it again to keep talking.'
  return null
}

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
  private awaitingUntil = 0
  private pending = 0
  private droppedTimer = 0
  private startTimer = 0
  // What of the transcript was already handed to a turn: turns before heardTurn, and the first
  // heardChars characters of heardTurn (later words merge into the same turn).
  private heardTurn = 0
  private heardChars = 0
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
    this.heardTurn = this.heardChars = 0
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
        (await navigator.mediaDevices
          .getUserMedia({
            audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true },
          })
          .catch(() => {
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
      // Created after an await, so on iPhone it starts suspended (silent levels, no sound). Not
      // awaited: a refused resume can stay pending until a tap, which playAudio retries.
      void this.context.resume().catch(() => undefined)
      this.input = this.analyse(this.mic)
      const peer = (this.peer = new RTCPeerConnection())
      this.audio = new Audio()
      this.audio.autoplay = true
      peer.addEventListener('track', ({ track }) => {
        if (this.peer !== peer || !this.audio) return
        const stream = new MediaStream([track])
        this.audio!.srcObject = stream
        this.playAudio()
        this.output = this.analyse(stream)
      })
      peer.addEventListener('connectionstatechange', () => {
        if (this.peer !== peer) return
        const dropped = () =>
          this.fail(new VoiceFailure('network', 'The voice connection dropped. Try again.'))
        clearTimeout(this.droppedTimer)
        if (peer.connectionState === 'failed') dropped()
        // A blip (a network switch) often heals itself; a connection that stays down does not.
        else if (peer.connectionState === 'disconnected')
          this.droppedTimer = window.setTimeout(dropped, DROPPED_MS)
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
        if (this.channel !== channel || this.snap.status === 'ended') return
        // Closing on our own end is expected; closing under a live session is a lost connection.
        if (this.snap.status === 'closing') this.finish()
        else this.fail(new VoiceFailure('network', 'The voice connection dropped. Try again.'))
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
      // session.started should follow within seconds; never leave "Connecting…" up forever.
      this.startTimer = window.setTimeout(() => {
        if (this.peer === peer && this.snap.status === 'connecting')
          this.fail(new VoiceFailure('network', SERVER_MESSAGES.network))
      }, START_MS)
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
  // False when nothing went (voice still connecting or closing): the screen sends it in writing.
  sendText(text: string) {
    const typed = text.trim().slice(0, 1500)
    if (!typed || !this.live) return false
    this.set({ transcript: [...this.snap.transcript, { role: 'user', text: typed }] })
    this.send('session.thinking.append', {
      delegation_id: null,
      content: `The candidate typed: ${typed}`,
    })
    this.markHeard()
    void this.answer(null, typed)
    return true
  }

  // Graceful close: send session.close and keep everything open until session.closed.
  // `now` releases at once (pagehide cannot wait for the final event).
  end(reason: LiveVoiceEndReason = 'user', now = false) {
    if (this.snap.status === 'ended' || this.snap.status === 'error' || this.snap.status === 'idle')
      return
    // Already closing (a time-limit or idle end, then the timer ticks again): keep its grace.
    if (this.snap.status === 'closing') return void (now && this.finish())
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
        clearTimeout(this.startTimer)
        this.startedAt = this.lastActivity = Date.now()
        this.ticker = window.setInterval(() => this.tick(), 100)
        this.set({ status: 'listening' })
        if (this.opening) {
          this.send('session.commentary.append', { delegation_id: null, content: this.opening })
          this.awaitingUntil = Date.now() + AUDIO_WAIT_MS
        }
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
      // Until the reply's audio starts, the coach is still thinking, not waiting on the student.
      this.awaitingUntil = Date.now() + AUDIO_WAIT_MS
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
    const said = this.snap.transcript
      .flatMap((turn, index) =>
        turn.role === 'user' && index >= this.heardTurn
          ? [turn.text.slice(index === this.heardTurn ? this.heardChars : 0).trim()]
          : [],
      )
      .filter(Boolean)
      .join(' ')
    this.markHeard()
    return said
  }

  private markHeard() {
    const turns = this.snap.transcript
    this.heardTurn = Math.max(0, turns.length - 1)
    this.heardChars = turns.at(-1)?.text.length ?? 0
  }

  // ...goes to the screen's own turn, whose reply is what voice says.
  private async relay(said: string) {
    if (!said) return "I didn't catch that. Could you say it again?"
    let timer: ReturnType<typeof setTimeout> | undefined
    const timeout = new Promise<never>((_, reject) => {
      timer = setTimeout(() => reject(new Error('The coach took too long')), DELEGATE_MS)
    })
    try {
      return (await Promise.race([this.delegate!(said), timeout])).slice(0, 1800)
    } finally {
      clearTimeout(timer)
    }
  }

  // Plays the coach's audio. A browser may refuse until the student touches the page (iPhone):
  // say so, and try again on the next tap, which also wakes a suspended audio context.
  private playAudio() {
    const audio = this.audio
    if (!audio) return
    void this.context?.resume().catch(() => undefined)
    audio.play().then(
      () => {
        if (this.audio === audio && this.snap.error?.code === 'audio') this.set({ error: null })
      },
      () => {
        if (this.audio !== audio) return
        this.set({ error: { code: 'audio', message: AUDIO_BLOCKED } })
        document.addEventListener('click', () => this.playAudio(), { once: true, capture: true })
      },
    )
  }

  private tick() {
    const now = Date.now()
    this.inputLevel = rms(this.input, this.buffer)
    this.outputLevel = rms(this.output, this.buffer)
    const speakingNow = this.snap.status === 'speaking'
    if (this.outputLevel > (speakingNow ? HOLDING_LEVEL : SPEAKING_LEVEL)) {
      this.speakingUntil = now + SPEAKING_HOLD_MS
      this.awaitingUntil = 0 // the reply's audio has started
    }
    const speaking = now < this.speakingUntil
    if (speaking || this.pending || this.snap.muted || this.inputLevel > TALKING_LEVEL)
      this.lastActivity = now
    if (now - this.startedAt > this.maxMs) return this.end('limit')
    if (!this.snap.notice && now - this.startedAt > this.maxMs - HEADS_UP_SECONDS * 1000)
      this.set({ notice: 'About 2 minutes left in this voice session' })
    if (now - this.lastActivity > this.idleMs) return this.end('idle')
    const status = speaking
      ? 'speaking'
      : this.pending || now < this.awaitingUntil
        ? 'thinking'
        : 'listening'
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
    // A blocked-sound notice belongs to the session that just ended.
    this.set({ status: 'ended', error: this.snap.error?.code === 'audio' ? null : this.snap.error })
  }

  private release() {
    this.starts++
    for (const request of this.requests) request.abort()
    this.requests.clear()
    this.queue = Promise.resolve()
    clearInterval(this.ticker)
    this.ticker = 0
    clearTimeout(this.closeTimer)
    clearTimeout(this.droppedTimer)
    clearTimeout(this.startTimer)
    this.awaitingUntil = 0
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
  // Leaving the screen releases the microphone now, not after a graceful close.
  useEffect(() => () => voice.end('user', true), [voice])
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
    // The blocked-sound notice, for a screen with no voice view to show it (a study session).
    blocked: error?.code === 'audio' ? error.message : null,
    status:
      // The blocked-sound notice is shown by the voice view, beside the orb.
      (error?.code === 'audio' ? undefined : error?.message) ??
      notice ??
      endNote(snapshot) ??
      (status === 'connecting'
        ? 'Connecting voice…'
        : status === 'closing'
          ? 'Ending voice…'
          : null),
  }
}
