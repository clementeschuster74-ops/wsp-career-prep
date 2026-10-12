import { useEffect, useRef, useState } from 'react'

// Live speech-to-text with the browser's built-in recognizer (Chrome, Edge, Safari; not Firefox).
// Nothing to install and no server; audio goes to the browser vendor's recognizer.

type Recognition = {
  continuous: boolean
  interimResults: boolean
  lang: string
  start: () => void
  stop: () => void
  abort: () => void
  onresult: ((e: { resultIndex: number; results: ArrayLike<ResultList> }) => void) | null
  onerror: ((e: { error: string }) => void) | null
  onend: (() => void) | null
}
type ResultList = ArrayLike<{ transcript: string }> & { isFinal: boolean }

const Recognizer = (() => {
  const w = window as unknown as Record<string, (new () => Recognition) | undefined>
  return w.SpeechRecognition ?? w.webkitSpeechRecognition
})()

export const speechSupported = !!Recognizer

const ERRORS: Record<string, string> = {
  'not-allowed': 'Microphone access is blocked. Allow it in your browser, or switch to typing.',
  'service-not-allowed':
    'Speech recognition isn’t available here. Switch to typing to answer instead.',
  'no-speech': 'Didn’t catch anything. Try again, a little closer to the mic.',
  network: 'Speech recognition needs a connection. Switch to typing, or try again.',
}

export function useSpeech() {
  const [listening, setListening] = useState(false)
  const [transcript, setTranscript] = useState('')
  // The end of `transcript` the recognizer may still change (shown lighter while it listens).
  const [interim, setInterim] = useState('')
  const [error, setError] = useState<string | null>(null)
  const rec = useRef<Recognition | null>(null)
  // Whether we still want to be listening. Browsers end a session on their own (a few seconds of
  // silence, or about a minute of talk); while this is set, a new one picks up where it left off.
  const wanted = useRef(false)
  // Text from earlier sessions of this same answer.
  const kept = useRef('')
  const latest = useRef('')

  const detach = (r: Recognition | null) => {
    if (!r) return
    r.onresult = r.onerror = r.onend = null
    r.abort()
  }
  useEffect(
    () => () => {
      wanted.current = false
      detach(rec.current)
    },
    [],
  )

  const show = (text: string) => {
    latest.current = text
    setTranscript(text)
  }

  const session = () => {
    const r = new Recognizer!()
    r.continuous = true
    r.interimResults = true
    r.lang = 'en-US'
    // Events from a session that's been replaced or stopped are ignored, so a late result can't
    // overwrite a newer answer.
    r.onresult = (e) => {
      if (rec.current !== r) return
      let text = ''
      let open = ''
      for (let i = 0; i < e.results.length; i++) {
        const said = e.results[i][0].transcript
        text += said
        if (!e.results[i].isFinal) open += said
      }
      show(kept.current + text.trim())
      setInterim(open.trim())
    }
    r.onerror = (e) => {
      if (rec.current !== r || e.error === 'aborted') return
      // Silence ends a session; that's handled by restarting, not an error.
      if (e.error === 'no-speech' && wanted.current) return
      wanted.current = false
      setError(ERRORS[e.error] ?? 'Something went wrong with the mic.')
    }
    r.onend = () => {
      if (rec.current !== r) return
      if (wanted.current) {
        kept.current = latest.current ? `${latest.current.trim()} ` : ''
        rec.current = session()
        return
      }
      rec.current = null
      setListening(false)
    }
    r.start()
    return r
  }

  const start = (from = '') => {
    if (!Recognizer) return
    detach(rec.current)
    setError(null)
    wanted.current = true
    kept.current = from ? `${from.trim()} ` : ''
    show(from)
    setInterim('')
    rec.current = session()
    setListening(true)
  }

  // Ends listening now; whatever was heard so far stays in `transcript`.
  const stop = () => {
    wanted.current = false
    const r = rec.current
    rec.current = null
    detach(r)
    setListening(false)
    setInterim('')
  }

  const set = (text: string) => show(text)
  return { listening, transcript, interim, setTranscript: set, error, start, stop }
}

// Reading text aloud for the drill's "interviewer": the ElevenLabs voice when it's set up on the
// server (server/voice.ts), otherwise the browser's built-in voice.
export const voiceSupported = typeof window !== 'undefined' && 'speechSynthesis' in window

// Whether the ElevenLabs voice is available, asked once.
let elevenReady: Promise<boolean> | null = null
const elevenLabs = () =>
  (elevenReady ??= fetch('/api/voice/status')
    .then((r) => (r.ok ? r.json() : null))
    .then((j) => !!j?.voice)
    .catch(() => false))

export function useVoice() {
  const [speaking, setSpeaking] = useState(false)
  // The line being spoken, so a newer line (or hush) can cut it off cleanly.
  const current = useRef<{ abort: AbortController; audio?: HTMLAudioElement; url?: string } | null>(
    null,
  )
  const stopCurrent = () => {
    const job = current.current
    if (!job) return
    job.abort.abort()
    job.audio?.pause()
    if (job.url) URL.revokeObjectURL(job.url)
    current.current = null
  }
  useEffect(
    () => () => {
      stopCurrent()
      window.speechSynthesis?.cancel()
    },
    [],
  )

  const browserSay = (text: string, onEnd?: () => void) => {
    if (!voiceSupported) {
      setSpeaking(false)
      return onEnd?.()
    }
    const u = new SpeechSynthesisUtterance(text)
    u.lang = 'en-US'
    u.rate = 1.02
    let done = false
    const finish = () => {
      if (done) return
      done = true
      clearTimeout(watchdog)
      setSpeaking(false)
      onEnd?.()
    }
    // Some browsers silently refuse to speak without a fresh click. If it hasn't started soon,
    // carry on without it (the line is on screen), so the mic still opens.
    const watchdog = setTimeout(() => {
      window.speechSynthesis.cancel()
      finish()
    }, 2500)
    u.onstart = () => clearTimeout(watchdog)
    u.onend = finish
    u.onerror = (e) => {
      clearTimeout(watchdog)
      setSpeaking(false)
      // Cancelled on purpose (replay, mute, leaving): don't treat it as finished.
      if (e.error !== 'interrupted' && e.error !== 'canceled') finish()
    }
    window.speechSynthesis.speak(u)
  }

  // Calls `onEnd` when done, so the mic can open next. A cancelled line never calls it.
  const say = (text: string, onEnd?: () => void) => {
    stopCurrent()
    window.speechSynthesis?.cancel()
    const job = { abort: new AbortController() } as NonNullable<typeof current.current>
    current.current = job
    setSpeaking(true)
    void (async () => {
      if (await elevenLabs()) {
        try {
          const res = await fetch('/api/voice', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ text }),
            signal: job.abort.signal,
          })
          if (!res.ok) throw new Error(`voice ${res.status}`)
          const url = URL.createObjectURL(await res.blob())
          if (current.current !== job) return URL.revokeObjectURL(url)
          const audio = new Audio(url)
          Object.assign(job, { audio, url })
          const finish = () => {
            if (current.current !== job) return
            stopCurrent()
            setSpeaking(false)
            onEnd?.()
          }
          audio.onended = finish
          audio.onerror = finish
          try {
            await audio.play()
          } catch {
            // The browser blocked playback (no recent click). The line is on screen; carry on
            // so the mic still opens rather than waiting for audio that won't come.
            finish()
          }
          return
        } catch {
          if (job.abort.signal.aborted) return
          // Anything else (network, server): fall back to the browser voice.
        }
      }
      if (current.current !== job) return
      current.current = null
      browserSay(text, onEnd)
    })()
  }
  const hush = () => {
    stopCurrent()
    window.speechSynthesis?.cancel()
    setSpeaking(false)
  }
  return { speaking, say, hush }
}
