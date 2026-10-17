import { useEffect, useRef, useState } from 'react'
import { dictationSupported, OpenAIRecognition, playLine } from './openaiVoice'

// Speech-to-text for every mic button: OpenAI's transcription through the workspace gateway
// (./openaiVoice), or the browser's own recognizer where the server has no OpenAI voice. Words
// arrive a phrase at a time, after each pause.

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

export const speechSupported = typeof window !== 'undefined' && dictationSupported()

const ERRORS: Record<string, string> = {
  'not-allowed': 'Microphone access is blocked. Allow it in your browser, or switch to typing.',
  'service-not-allowed': 'Dictation isn’t available here. Switch to typing to answer instead.',
  'no-speech': 'Didn’t catch anything. Try again, a little closer to the mic.',
  network: 'Dictation needs a connection. Switch to typing, or try again.',
  'audio-capture': 'No microphone found. Connect one, or switch to typing.',
  transcription: 'Couldn’t turn that recording into words. Try again, or switch to typing.',
}
// The longest a stop waits for the last words (a recognizer that never ends).
const FINISH_MS = 35_000

export function useSpeech() {
  const [listening, setListening] = useState(false)
  // Stopped, with the last words still on their way (listening stays true until they land).
  const [transcribing, setTranscribing] = useState(false)
  const [transcript, setTranscript] = useState('')
  const [error, setError] = useState<string | null>(null)
  const rec = useRef<Recognition | null>(null)
  // Whether we still want to be listening. A recognizer ends a session on its own (silence, a time
  // cap); while this is set, a new one picks up where it left off.
  const wanted = useRef(false)
  // Text from earlier sessions of this same answer.
  const kept = useRef('')
  const latest = useRef('')
  // A stop waiting for the last words: called with the whole answer once they're in.
  const finishing = useRef<((text: string) => void) | null>(null)

  const detach = (r: Recognition | null) => {
    if (!r) return
    r.onresult = r.onerror = r.onend = null
    r.abort()
  }
  // Drops the recognizer and any words still on their way.
  const drop = () => {
    wanted.current = false
    finishing.current = null
    const r = rec.current
    rec.current = null
    detach(r)
    setTranscribing(false)
  }
  useEffect(() => drop, [])

  const show = (text: string) => {
    latest.current = text
    setTranscript(text)
  }
  const finish = () => {
    rec.current = null
    setListening(false)
    setTranscribing(false)
    const done = finishing.current
    finishing.current = null
    done?.(latest.current)
  }

  const session = () => {
    const r = new (OpenAIRecognition as unknown as new () => Recognition)()
    r.continuous = true
    r.interimResults = true
    r.lang = 'en-US'
    // Events from a session that's been replaced or dropped are ignored, so a late result can't
    // overwrite a newer answer.
    r.onresult = (e) => {
      if (rec.current !== r) return
      let text = ''
      for (let i = 0; i < e.results.length; i++) text += e.results[i][0].transcript
      show(kept.current + text.trim())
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
      finish()
    }
    r.start()
    return r
  }

  const start = (from = '') => {
    if (!speechSupported) return
    drop()
    setError(null)
    wanted.current = true
    kept.current = from ? `${from.trim()} ` : ''
    show(from)
    rec.current = session()
    setListening(true)
  }

  // Ends listening: the mic closes now, and the words still being transcribed land in `transcript`
  // (listening stays true until they have). Resolves with the whole answer; a start, abort or
  // setTranscript meanwhile drops the late words and it never resolves.
  const stop = () =>
    new Promise<string>((resolve) => {
      wanted.current = false
      const r = rec.current
      if (!r) {
        setListening(false)
        return resolve(latest.current)
      }
      if (finishing.current) return (finishing.current = resolve)
      finishing.current = resolve
      setTranscribing(true)
      r.stop()
      setTimeout(() => {
        if (rec.current !== r) return
        detach(r)
        finish()
      }, FINISH_MS)
    })

  // Ends listening now, without the words still on their way.
  const abort = () => {
    drop()
    setListening(false)
  }

  // The answer's text, set by the screen (cleared after a send): words still on their way go.
  const set = (text: string) => {
    if (finishing.current) abort()
    show(text)
  }
  return { listening, transcribing, transcript, setTranscript: set, error, start, stop, abort }
}

// Reading text aloud: OpenAI's voice when the server has it (gpt-4o-mini-tts, through the
// workspace gateway's /api/voice; ./openaiVoice playLine), otherwise the browser's built-in voice.
export const voiceSupported = typeof window !== 'undefined' && 'speechSynthesis' in window

export function useVoice() {
  const [speaking, setSpeaking] = useState(false)
  // The line being spoken, so a newer line (or hush) can cut it off cleanly.
  const current = useRef<ReturnType<typeof playLine> | null>(null)
  const stopCurrent = () => {
    current.current?.stop()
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
    const job = playLine(text)
    current.current = job
    setSpeaking(true)
    void job.done.then((how) => {
      if (current.current !== job) return
      current.current = null
      // Failed: the browser's voice says it, so a mock never goes silent.
      if (how === 'failed') return browserSay(text, onEnd)
      setSpeaking(false)
      // Held back by the browser: the line is on screen; carry on so the mic still opens.
      onEnd?.()
    })
  }
  const hush = () => {
    stopCurrent()
    window.speechSynthesis?.cancel()
    setSpeaking(false)
  }
  return { speaking, say, hush }
}
