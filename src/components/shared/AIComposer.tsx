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
import { addCoachFiles, COACH_FILE_ACCEPT, MAX_FILE_BYTES, type CoachFile } from '@/lib/coachBridge'
import { VOICE_UNAVAILABLE } from '@/lib/liveVoice'
import { exit } from '@/lib/motion'
import { resumeText, type Resume } from '@/lib/resumes'
import { speechSupported, useSpeech, useVoice, voiceSupported } from '@/lib/speech'
import { startWaveform } from '@/lib/waveform'
import './AIComposer.css'

// One row of the + menu: an icon in a circle and the title; the short line under it is only read
// out (aria-describedby).
export type Action = { icon: LucideIcon; label: string; detail?: string; onClick: () => void }

// Chat and study attach a bank question the same way.
// oxlint-disable-next-line react/only-export-components -- shared with the composer by CoachStart, SessionView and DrillPanel; a move would edit DrillPanel, which other work owns
export const attachQuestion = (onClick: () => void): Action => ({
  icon: BookOpen,
  label: 'Attach question',
  detail: 'Choose from Questions',
  onClick,
})

// Text files staged for the next message, as Chat stages them (the rules are in coachBridge): the
// + menu's Add files row, the hidden file input it opens, and the removable chips; `attachResume`
// stages a Resume Builder resume as one more text file. `notify` shows why a pick was refused
// ('' clears it); `field` gets focus back after a pick or a removal.
// oxlint-disable-next-line react/only-export-components -- the composer's file staging, kept beside it for CoachStart and SessionView; a move gains nothing but fast refresh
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
    attachResume: async (resume: Resume) => {
      const file = new File([resumeText(resume)], `${resume.title || 'Resume'}.txt`, {
        type: 'text/plain',
      })
      const next = files.some((f) => f.name === file.name)
        ? 'That resume is already attached.'
        : file.size > MAX_FILE_BYTES
          ? 'This resume is too long to attach. Paste the part you want reviewed instead.'
          : await addCoachFiles(files, [file], text)
      if (typeof next === 'string') notify(next)
      else done(next)
    },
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
  transcribing = false,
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
  voiceOrb,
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
  // Dictation stopped, its last words being turned into text (they land in the field after).
  transcribing?: boolean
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
  // While voice is on, a small orb before Mute (study: GPT-Live's state where no voice view shows it).
  voiceOrb?: ReactNode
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
  // A mic or voice error goes once the student types instead (it comes back if it happens again);
  // while voice is on, the line is the call's own (connecting, the time notice) and stays.
  const [typedPast, setTypedPast] = useState<string | null>(null)
  if (typedPast && typedPast !== error) setTypedPast(null)
  const shownError = error && error !== typedPast ? error : null
  const status =
    shownError || notice || (recording ? (transcribing ? 'Transcribing…' : 'Listening') : '')
  // The recorder speaks for itself; only screen readers hear "Listening".
  const quietStatus = recording && !transcribing && !shownError && !notice
  const ready = !disabled && !busy && (sendEmpty || !!value.trim())
  const send = () => {
    if (ready) onSend()
  }
  // Send pressed while recording: it goes once the last words are in the field.
  const sendAfter = useRef(false)
  const sendNow = useEffectEvent(() => {
    if (value.trim()) send()
    else toField()
  })
  useEffect(() => {
    if (!sendAfter.current || dictating) return
    sendAfter.current = false
    sendNow()
  }, [dictating])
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
          onChange={(event) => {
            if (error && !voiceActive) setTypedPast(error)
            onChange(event.target.value)
          }}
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
                  if (!transcribing) onDictate()
                  sendAfter.current = true
                }}
              >
                <ArrowUp size={20} aria-hidden="true" />
              </button>
            </>
          ) : voiceActive ? (
            <>
              {voiceOrb}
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

// The recorder's waveform (lib/waveform), drawn while `on`; the recognizer's words (`heard`)
// stand in for the mic's level when that isn't available.
function useWaveform(on: boolean, heard: string) {
  const canvas = useRef<HTMLCanvasElement>(null)
  const words = useRef(0)
  useEffect(() => {
    if (on && heard) words.current = performance.now()
  }, [on, heard])
  useEffect(() => {
    if (on && canvas.current) return startWaveform(canvas.current, () => words.current)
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
                  <span id={`${id}-${i}-detail`} className="sr-only">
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
// `soFar` is the reply as far as it has been written: shown as the message it will become, while a
// screen reader still hears only the label, then the finished message.
export function Typing({
  label,
  soFar,
  children,
}: {
  label: string
  soFar?: string
  children?: ReactNode
}) {
  return soFar ? (
    <p role="status" aria-label={label} className="wsp-conversation-message" data-speaker="coach">
      <span className="sr-only">{label}</span>
      <span aria-hidden="true">{soFar}</span>
    </p>
  ) : (
    <p
      role="status"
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
// oxlint-disable-next-line react/only-export-components -- the composer's voice hook for study and mock; a move would edit MockCoordinator, which other work owns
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
    void speech.stop()
    setWaiting(true)
    voice.say(text, () => {
      if (turn !== playback.current || !live.current) return
      setWaiting(false)
      if (!mutedRef.current) speech.start(draft)
    })
  }
  const readReply = useEffectEvent(speakReply)
  // Closes the mic, keeping what it heard in the draft (its last words land there too: remember).
  const stopListening = () => {
    if (speech.listening) setDraft(speech.transcript)
    void speech.stop()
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
    // oxlint-disable-next-line react/set-state-in-effect -- leaving the screen must stop the mic and playback (external systems); the state reset is part of that same end()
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
    transcribing: speech.transcribing,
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
      // Typing takes over, and Cancel puts the draft back: words still on their way would
      // overwrite it.
      if (speech.listening) speech.abort()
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
      speech.abort()
      voice.hush()
      speech.setTranscript('')
    },
  }
}
