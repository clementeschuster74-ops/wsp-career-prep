import {
  ArrowUp,
  AudioLines,
  BookOpen,
  Mic,
  MicOff,
  Paperclip,
  Plus,
  Square,
  X,
  type LucideIcon,
} from 'lucide-react'
import {
  useEffect,
  useEffectEvent,
  useId,
  useLayoutEffect,
  useRef,
  useState,
  type KeyboardEvent,
  type ReactNode,
  type Ref,
  type RefObject,
} from 'react'
import { addCoachFiles, COACH_FILE_ACCEPT, type CoachFile } from '@/lib/coachBridge'
import { rms, VOICE_UNAVAILABLE } from '@/lib/liveVoice'
import { exit } from '@/lib/motion'
import { speechSupported, useSpeech, useVoice, voiceSupported } from '@/lib/speech'
import './AIComposer.css'

// One row of the + menu: an icon in a circle, the title, and a short line under it.
export type Action = { icon: LucideIcon; label: string; detail?: string; onClick: () => void }

// Chat and study attach a bank question the same way.
export const attachQuestion = (onClick: () => void): Action => ({
  icon: BookOpen,
  label: 'Attach question',
  detail: 'Choose from Questions',
  onClick,
})

// Text files staged for the next message, as Chat stages them (the rules are in coachBridge): the
// + menu's Add files row, the hidden file input it opens, and the removable chips. `notify` shows
// why a pick was refused ('' clears it); `field` gets focus back after a pick or a removal.
export function useComposerFiles(
  text: string,
  notify: (message: string) => void,
  field: RefObject<HTMLTextAreaElement | null>,
) {
  const [files, setFiles] = useState<CoachFile[]>([])
  const picker = useRef<HTMLInputElement>(null)
  const done = (next: CoachFile[]) => {
    setFiles(next)
    notify('')
    field.current?.focus()
  }
  return {
    files,
    clear: () => setFiles([]),
    action: {
      icon: Paperclip,
      label: 'Add files',
      detail: 'Upload from computer',
      onClick: () => picker.current?.click(),
    } satisfies Action,
    chips: files.length > 0 && (
      <ul className="wsp-composer-files" aria-label="Attached files">
        {files.map((file) => (
          <li key={`${file.name}:${file.size}`} className="wsp-composer-chip">
            <span>{file.name}</span>
            <button
              type="button"
              aria-label={`Remove ${file.name}`}
              title={`Remove ${file.name}`}
              onClick={() => done(files.filter((f) => f !== file))}
            >
              <X size={16} aria-hidden="true" />
            </button>
          </li>
        ))}
      </ul>
    ),
    input: (
      <input
        ref={picker}
        type="file"
        multiple
        accept={COACH_FILE_ACCEPT}
        hidden
        onChange={async (event) => {
          const picked = [...(event.currentTarget.files ?? [])]
          event.currentTarget.value = ''
          if (picked.length === 0) return
          const next = await addCoachFiles(files, picked, text)
          if (typeof next === 'string') notify(next)
          else done(next)
        }}
      />
    ),
  }
}

// How long a silence ends a spoken answer in study and setup (the words are in the field). The
// browser reports words as they're heard and nothing during silence (its own restarts after a
// quiet spell keep the text as is), so this is time since the last word. Explaining a concept
// out loud has thinking pauses of two to three seconds; 3.5s lets those pass without a long wait.
export const PAUSE_TO_SEND = 3500

// Dictating, the composer turns into a recorder, as in ChatGPT: Cancel (the words go, the draft
// comes back) in place of +, the waveform of the mic across the field, Stop (the words land in the
// field, ready to edit) and Send. The words stay out of sight until then.
// One composer for every AI conversation. With voice on it stays the same pill, as on a call: the
// field still takes typing (Enter sends it), and mute and end take the place of dictate, voice and
// send. `mode` sits in the free space before them: the AI Coach's removable mode chip, or the fixed
// mode inside a conversation. `attachment` sits in a row above the field (a question attached in
// study). `sendEmpty`: the attachment can be sent without words. `popover` is a panel that rises from it (the AI Coach's question picker). Without
// `onVoice` there is no voice button; without `actions`, no + menu.
export function AIComposer({
  value,
  onChange,
  onSend,
  label,
  placeholder = 'Ask Coach',
  inputRef,
  busy = false,
  disabled = false,
  dictating = false,
  onDictate,
  onVoice,
  voiceReady = speechSupported && voiceSupported,
  actions,
  error,
  voiceActive = false,
  voiceMicOff = false,
  onMuteVoice,
  onEndVoice,
  mode,
  attachment,
  sendEmpty = false,
  popover,
}: {
  value: string
  onChange: (value: string) => void
  onSend: () => void
  label: string
  placeholder?: string
  inputRef?: Ref<HTMLTextAreaElement>
  busy?: boolean
  disabled?: boolean
  dictating?: boolean
  onDictate: () => void
  onVoice?: () => void
  // Whether this browser can run the voice behind `onVoice` (GPT-Live needs only WebRTC).
  voiceReady?: boolean
  actions: Action[]
  error?: string | null
  voiceActive?: boolean
  // The mic is off: muted, or closed on the student's turn (typing, nothing heard, a mic error).
  // The toggle then shows muted, and pressing it opens the mic.
  voiceMicOff?: boolean
  onMuteVoice?: () => void
  onEndVoice?: () => void
  mode?: ReactNode
  attachment?: ReactNode
  sendEmpty?: boolean
  popover?: ReactNode
}) {
  const [notice, setNotice] = useState('')
  const statusId = useId()
  const recording = dictating && !voiceActive
  // The draft before dictation started, which Cancel brings back.
  const before = useRef('')
  const wave = useWaveform(recording, value)
  const form = useRef<HTMLFormElement>(null)
  const stop = useRef<HTMLButtonElement>(null)
  // Starting, focus moves to Stop (its own button, so no tooltip of the mic lingers on it).
  useEffect(() => {
    if (recording) stop.current?.focus()
  }, [recording])
  // Back to the field, the caret after the words.
  const toField = () =>
    setTimeout(() => {
      const el = form.current?.querySelector('textarea')
      el?.focus()
      el?.setSelectionRange(el.value.length, el.value.length)
    })
  const status = error || notice || (recording ? 'Listening' : '')
  // The recorder speaks for itself; only screen readers hear "Listening".
  const quietStatus = recording && !error && !notice
  const ready = !disabled && !busy && (sendEmpty || !!value.trim())
  const send = () => {
    if (ready) onSend()
  }
  // Voice on with the words arriving in the field (study, setup): a pause sends them, as in
  // conversation. Drills and mock interviews hear the answer themselves and keep the field for typing.
  const sendOnPause = useEffectEvent(send)
  useEffect(() => {
    if (!voiceActive || voiceMicOff || !dictating || !value.trim()) return
    const t = setTimeout(sendOnPause, PAUSE_TO_SEND)
    return () => clearTimeout(t)
  }, [voiceActive, voiceMicOff, dictating, value])
  return (
    <div className="wsp-composer-wrap">
      {status && (
        <p id={statusId} className={quietStatus ? 'sr-only' : 'wsp-composer-status'} role="status">
          {/* The live region stays; each new status fades in inside it. */}
          <span key={status} className="enter-fade">
            {status}
          </span>
        </p>
      )}
      <form
        ref={form}
        className="ai-composer wsp-ai-composer"
        data-recording={recording || undefined}
        onSubmit={(event) => {
          event.preventDefault()
          send()
        }}
      >
        {attachment && <div className="wsp-composer-attachment">{attachment}</div>}
        {recording ? (
          <div className="wsp-composer-more">
            <button
              type="button"
              className="wsp-composer-plus wsp-composer-cancel"
              aria-label="Cancel dictation"
              title="Cancel dictation"
              onClick={() => {
                onDictate()
                onChange(before.current)
                toField()
              }}
            >
              <X size={20} aria-hidden="true" />
            </button>
          </div>
        ) : (
          <ActionsMenu actions={actions} disabled={busy || disabled} />
        )}
        {recording && (
          <canvas ref={wave} className="wsp-composer-wave enter-fade" aria-hidden="true" />
        )}
        <textarea
          hidden={recording}
          ref={inputRef}
          aria-label={label}
          aria-describedby={status ? statusId : undefined}
          rows={1}
          value={value}
          disabled={disabled}
          onChange={(event) => onChange(event.target.value)}
          placeholder={voiceActive && dictating ? 'Listening… pause to send' : placeholder}
          onKeyDown={(event) => {
            if (event.key === 'Enter' && !event.shiftKey && !event.nativeEvent.isComposing) {
              event.preventDefault()
              send()
            }
          }}
        />
        {/* Voice on and off share the button in each slot (same key), so focus stays put when
            voice starts or ends. */}
        <div className="wsp-composer-controls">
          {!recording && mode}
          {recording ? (
            <>
              <button
                key="stop"
                ref={stop}
                type="button"
                className="wsp-composer-stop"
                aria-label="Stop dictation"
                title="Stop dictation"
                onClick={() => {
                  onDictate()
                  toField()
                }}
              >
                <Square size={14} fill="currentColor" aria-hidden="true" />
              </button>
              {/* Ready the moment the mic opens; with nothing heard yet it just stops. */}
              <button
                key="send"
                type="button"
                className="wsp-composer-send"
                aria-label="Send"
                disabled={disabled || busy}
                onClick={() => {
                  if (value.trim()) return send()
                  onDictate()
                  toField()
                }}
              >
                <ArrowUp size={20} aria-hidden="true" />
              </button>
            </>
          ) : voiceActive ? (
            <>
              <button
                key="mic"
                type="button"
                className="wsp-composer-mute"
                // One name, its state in aria-pressed; the tooltip says the same
                aria-label="Mute microphone"
                aria-pressed={voiceMicOff}
                title="Mute microphone"
                disabled={disabled}
                onClick={onMuteVoice}
              >
                <MicOff size={20} aria-hidden="true" />
              </button>
              <button
                key="voice"
                type="button"
                className="wsp-composer-end"
                aria-label="End voice"
                title="End voice"
                disabled={disabled}
                onClick={onEndVoice}
              >
                <X size={20} aria-hidden="true" />
              </button>
            </>
          ) : (
            <>
              <button
                key="mic"
                type="button"
                aria-label="Start dictation"
                title="Start dictation"
                disabled={disabled || busy}
                onClick={() => {
                  setNotice(
                    speechSupported
                      ? ''
                      : 'Dictation is unavailable in this browser. You can keep typing.',
                  )
                  before.current = value
                  if (speechSupported) onDictate()
                }}
              >
                <Mic size={20} aria-hidden="true" />
              </button>
              {/* Unavailable (this browser, or the server has no voice) it stays in place, dimmed,
                  and says why on hover, focus and press. */}
              {onVoice && (
                <button
                  key="voice"
                  type="button"
                  aria-label="Start voice conversation"
                  title={voiceReady ? 'Start voice conversation' : VOICE_UNAVAILABLE}
                  aria-disabled={!voiceReady || undefined}
                  disabled={disabled || busy}
                  onClick={() => {
                    setNotice(voiceReady ? '' : VOICE_UNAVAILABLE)
                    if (voiceReady) onVoice()
                  }}
                >
                  <AudioLines size={20} aria-hidden="true" />
                </button>
              )}
              <button
                key="send"
                type="submit"
                className="wsp-composer-send"
                aria-label="Send"
                disabled={!ready}
              >
                <ArrowUp size={20} aria-hidden="true" />
              </button>
            </>
          )}
        </div>
      </form>
      {popover}
    </div>
  )
}

// The recorder's waveform, as in ChatGPT: the mic's loudness over the last seconds, sliding in from
// the right, a rounded bar for each moment and a dot where it was quiet, drawn on a canvas every
// frame. Without the mic's level (no access, or audio held back) it follows the recognizer instead:
// bars while words are coming in. Under reduced motion it steps instead of gliding.
const SLOT = 5
const MOMENT = 70
function useWaveform(on: boolean, heard: string) {
  const canvas = useRef<HTMLCanvasElement>(null)
  const words = useRef(0)
  useEffect(() => {
    if (on && heard) words.current = performance.now()
  }, [on, heard])
  useEffect(() => {
    const el = canvas.current
    const g = el?.getContext('2d')
    if (!on || !el || !g) return
    const glide = !matchMedia('(prefers-reduced-motion: reduce)').matches
    let stopped = false
    let frame = 0
    let stream: MediaStream | undefined
    let context: AudioContext | undefined
    let analyser: AnalyserNode | null = null
    let buffer = new Float32Array(0)
    navigator.mediaDevices?.getUserMedia?.({ audio: true }).then(
      (s) => {
        stream = s
        if (stopped) return s.getTracks().forEach((t) => t.stop())
        context = new AudioContext()
        void context.resume().catch(() => {})
        analyser = context.createAnalyser()
        analyser.fftSize = 1024
        context.createMediaStreamSource(s).connect(analyser)
        buffer = new Float32Array(analyser.fftSize)
      },
      () => {},
    )
    const levels: number[] = []
    let peak = 0
    let last = performance.now()
    let colors = { bar: '', dot: '', at: -Infinity }
    const draw = (now: number) => {
      frame = requestAnimationFrame(draw)
      const heardMic = analyser && context?.state === 'running'
      const level = heardMic
        ? Math.sqrt(rms(analyser, buffer))
        : now - words.current < 350
          ? 0.3 + 0.5 * Math.random()
          : 0
      peak = Math.max(peak, level)
      // A late frame fills the moments it missed with what it hears now, not silence.
      while (now - last >= MOMENT) {
        levels.push(peak)
        peak = level
        last += MOMENT
      }
      const ratio = devicePixelRatio || 1
      const w = el.clientWidth
      const h = el.clientHeight
      if (el.width !== Math.round(w * ratio) || el.height !== Math.round(h * ratio)) {
        el.width = Math.round(w * ratio)
        el.height = Math.round(h * ratio)
      }
      // The theme's colors, read now and then (a theme switch shows within half a second).
      if (now - colors.at > 500) {
        const style = getComputedStyle(el)
        colors = { bar: style.color, dot: style.getPropertyValue('--color-muted'), at: now }
      }
      g.setTransform(ratio, 0, 0, ratio, 0, 0)
      g.clearRect(0, 0, w, h)
      const shift = glide ? ((now - last) / MOMENT) * SLOT : 0
      const count = Math.ceil(w / SLOT) + 1
      if (levels.length > count) levels.splice(0, levels.length - count)
      g.lineCap = 'round'
      g.lineWidth = 2.25
      // The moment still being heard slides in at the right edge, then the earlier ones.
      for (let i = -1; i < count; i++) {
        const x = w - SLOT / 2 - i * SLOT - shift
        if (x < SLOT / 2) break
        if (x > w - 1.5) continue
        const v = i < 0 ? peak : (levels[levels.length - 1 - i] ?? 0)
        if (v < 0.12) {
          g.fillStyle = colors.dot
          g.beginPath()
          g.arc(x, h / 2, 1, 0, Math.PI * 2)
          g.fill()
        } else {
          const half = Math.max(2, (v * h * 0.72) / 2)
          g.strokeStyle = colors.bar
          g.beginPath()
          g.moveTo(x, h / 2 - half)
          g.lineTo(x, h / 2 + half)
          g.stroke()
        }
      }
    }
    frame = requestAnimationFrame(draw)
    return () => {
      stopped = true
      cancelAnimationFrame(frame)
      stream?.getTracks().forEach((t) => t.stop())
      void context?.close().catch(() => undefined)
    }
  }, [on])
  return canvas
}

// The + menu: a menu button whose rows rise above the composer. Arrows, Home and End move; Enter
// or Space runs a row; Escape (back to +), Tab or a click elsewhere closes it, playing its exit.
// While the composer is busy the rows stay in the list, dimmed, and do nothing.
function ActionsMenu({ actions, disabled }: { actions: Action[]; disabled: boolean }) {
  const [open, setOpen] = useState(false)
  const plus = useRef<HTMLButtonElement>(null)
  const menu = useRef<HTMLDivElement>(null)
  const id = useId()
  const items = () => [...(menu.current?.querySelectorAll<HTMLElement>('[role="menuitem"]') ?? [])]
  const close = (focusPlus = true) => {
    exit(menu.current, () => setOpen(false))
    if (focusPlus) plus.current?.focus()
  }
  useEffect(() => {
    if (!open) return
    items()[0]?.focus()
    const outside = (event: PointerEvent) => {
      const target = event.target as Node
      if (!menu.current?.contains(target) && !plus.current?.contains(target)) close(false)
    }
    document.addEventListener('pointerdown', outside)
    return () => document.removeEventListener('pointerdown', outside)
  }, [open])
  const onMenuKey = (event: KeyboardEvent) => {
    const list = items()
    const i = list.indexOf(document.activeElement as HTMLElement)
    const to: Record<string, number> = {
      ArrowDown: i + 1,
      ArrowUp: i - 1,
      Home: 0,
      End: list.length - 1,
    }
    if (event.key in to) {
      event.preventDefault()
      list[(to[event.key] + list.length) % list.length]?.focus()
    } else if (event.key === 'Escape') {
      event.preventDefault()
      event.stopPropagation()
      close()
    } else if (event.key === 'Tab') close(false)
  }
  return (
    <div className="wsp-composer-more" hidden={actions.length === 0}>
      <button
        ref={plus}
        type="button"
        className="wsp-composer-plus"
        aria-label="Coach actions"
        title="Coach actions"
        aria-haspopup="menu"
        aria-expanded={open}
        aria-controls={open ? id : undefined}
        onClick={() => (open ? close(false) : setOpen(true))}
        onKeyDown={(event) => {
          if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
            event.preventDefault()
            setOpen(true)
          }
        }}
      >
        <Plus size={20} aria-hidden="true" />
      </button>
      {open && (
        <div
          ref={menu}
          id={id}
          role="menu"
          aria-label="Coach actions"
          className="wsp-composer-menu"
          onKeyDown={onMenuKey}
        >
          {actions.map(({ icon: Icon, label, detail, onClick }, i) => (
            <button
              type="button"
              role="menuitem"
              key={label}
              aria-disabled={disabled || undefined}
              aria-labelledby={`${id}-${i}`}
              aria-describedby={detail ? `${id}-${i}-detail` : undefined}
              onClick={() => {
                if (disabled) return
                close()
                onClick()
              }}
            >
              <span className="wsp-composer-menu-icon">
                <Icon size={20} strokeWidth={1.75} aria-hidden="true" />
              </span>
              <span className="min-w-0">
                <span id={`${id}-${i}`} className="wsp-composer-menu-title">
                  {label}
                </span>
                {detail && (
                  <span id={`${id}-${i}-detail`} className="wsp-composer-menu-detail">
                    {detail}
                  </span>
                )}
              </span>
            </button>
          ))}
        </div>
      )}
    </div>
  )
}

// The calm "working on it" mark in every AI conversation: three dots that fade in turn (still
// under reduced motion). `children` is visible text; otherwise `label` is read to screen readers.
export function Typing({ label, children }: { label: string; children?: ReactNode }) {
  return (
    <p
      className="enter-fade flex items-center gap-2 py-2 text-[13.5px] text-muted"
      aria-label={label}
    >
      {children ?? <span className="sr-only">{label}</span>}
      <span className="flex gap-1" aria-hidden="true">
        {[0, 1, 2].map((i) => (
          <span key={i} className="wsp-typing-dot size-1.5 rounded-full bg-icon-muted" />
        ))}
      </span>
    </p>
  )
}

// Voice in study and setup: each reply is read aloud, then the mic opens and the words fill the
// field (a pause sends them, see AIComposer). Mute turns off only the mic; typing takes over from
// the mic until the next reply or a press of the mic toggle. Plain dictation (voice off) never
// sends an unfinished draft.
export function useConversationVoice(
  draft: string,
  setDraft: (value: string) => void,
  reply: string,
  active = true,
) {
  const speech = useSpeech()
  const voice = useVoice()
  const [enabled, setEnabled] = useState(false)
  const [muted, setMuted] = useState(false)
  // Waiting on the coach: a reply being read aloud, or a sent answer not yet answered. The mic
  // opens by itself after that, so it isn't "off".
  const [waiting, setWaiting] = useState(false)
  const live = useRef(false)
  const mutedRef = useRef(false)
  const playback = useRef(0)
  const speakReply = (text: string) => {
    if (!live.current) return
    const turn = ++playback.current
    speech.stop()
    setWaiting(true)
    voice.say(text, () => {
      if (turn !== playback.current || !live.current) return
      setWaiting(false)
      if (!mutedRef.current) speech.start(draft)
    })
  }
  const readReply = useEffectEvent(speakReply)
  // Closes the mic, keeping what it heard in the draft.
  const stopListening = () => {
    if (speech.listening) setDraft(speech.transcript)
    speech.stop()
  }
  const end = () => {
    live.current = false
    playback.current++
    stopListening()
    voice.hush()
    setEnabled(false)
    setMuted(false)
    setWaiting(false)
    mutedRef.current = false
  }
  const deactivate = useEffectEvent(end)
  useLayoutEffect(() => {
    if (!active) deactivate()
    return () => {
      live.current = false
    }
  }, [active])
  useEffect(() => {
    readReply(reply)
  }, [reply])
  const remember = useEffectEvent(() => {
    if (speech.listening) setDraft(speech.transcript)
  })
  useEffect(() => {
    remember()
  }, [speech.transcript, speech.listening])
  const micOff = enabled && (muted || (!waiting && !speech.listening))
  return {
    speech,
    voiceActive: enabled,
    voiceMicOff: micOff,
    // On, reading the latest reply aloud; or, with a message just sent, waiting for its reply.
    onVoice: (awaitingReply = false) => {
      live.current = true
      setEnabled(true)
      if (awaitingReply) setWaiting(true)
      else speakReply(reply)
    },
    onEndVoice: end,
    onMuteVoice: () => {
      mutedRef.current = !micOff
      setMuted(mutedRef.current)
      if (mutedRef.current) stopListening()
      else if (!voice.speaking) {
        setWaiting(false)
        speech.start(draft)
      }
    },
    onChange: (value: string) => {
      if (live.current && speech.listening) speech.stop()
      setDraft(value)
    },
    onDictate: () => {
      if (speech.listening) stopListening()
      else {
        voice.hush()
        speech.start(draft)
      }
    },
    beforeSend: () => {
      playback.current++
      if (live.current) setWaiting(true)
      speech.stop()
      voice.hush()
      speech.setTranscript('')
    },
  }
}
