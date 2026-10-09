import { ArrowUp, AudioLines, Mic, MicOff, Plus, X } from 'lucide-react'
import {
  useEffect,
  useEffectEvent,
  useId,
  useLayoutEffect,
  useRef,
  useState,
  type ReactNode,
  type Ref,
} from 'react'
import { speechSupported, useSpeech, useVoice, voiceSupported } from '@/lib/speech'
import './AIComposer.css'

type Action = { label: string; onClick: () => void }

// One composer for every AI conversation. With voice on it stays the same pill, as on a call: the
// field still takes typing (Enter sends it), and mute and end take the place of dictate, voice and
// send. `mode` sits in the free space before them: the AI Coach's removable mode chip, or the fixed
// mode inside a conversation.
// Without `onVoice` there is no voice button.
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
  actions,
  error,
  voiceActive = false,
  voiceMuted = false,
  onMuteVoice,
  onEndVoice,
  mode,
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
  actions: Action[]
  error?: string | null
  voiceActive?: boolean
  voiceMuted?: boolean
  onMuteVoice?: () => void
  onEndVoice?: () => void
  mode?: ReactNode
}) {
  const [notice, setNotice] = useState('')
  const menu = useRef<HTMLDetailsElement>(null)
  const statusId = useId()
  const status = error || notice || (dictating && !voiceActive ? 'Dictating · Stop to edit' : '')
  const send = () => {
    if (!disabled && !busy && value.trim()) onSend()
  }
  // Voice on with the words arriving in the field (study, setup): a pause sends them, as in
  // conversation. Drills and mock interviews hear the answer themselves and keep the field for typing.
  const sendOnPause = useEffectEvent(send)
  useEffect(() => {
    if (!voiceActive || voiceMuted || !dictating || !value.trim()) return
    const t = setTimeout(sendOnPause, 2500)
    return () => clearTimeout(t)
  }, [voiceActive, voiceMuted, dictating, value])
  return (
    <div className="wsp-composer-wrap">
      {status && (
        <p id={statusId} className="wsp-composer-status" role="status">
          {status}
        </p>
      )}
      <form
        className="ai-composer wsp-ai-composer"
        onSubmit={(event) => {
          event.preventDefault()
          send()
        }}
      >
        <details
          ref={menu}
          className="wsp-composer-more"
          onKeyDown={(event) => {
            if (event.key === 'Escape' && menu.current) {
              menu.current.open = false
              menu.current.querySelector('summary')?.focus()
            }
          }}
        >
          <summary aria-label="Coach actions" title="Coach actions">
            <Plus size={20} aria-hidden="true" />
          </summary>
          <div className="wsp-composer-menu">
            {actions.map((action) => (
              <button
                type="button"
                key={action.label}
                disabled={busy || disabled}
                onClick={() => {
                  if (menu.current) menu.current.open = false
                  menu.current?.querySelector('summary')?.focus()
                  action.onClick()
                }}
              >
                {action.label}
              </button>
            ))}
          </div>
        </details>
        <textarea
          ref={inputRef}
          aria-label={label}
          aria-describedby={status ? statusId : undefined}
          rows={1}
          value={value}
          readOnly={dictating && !voiceActive}
          disabled={disabled}
          onChange={(event) => onChange(event.target.value)}
          placeholder={placeholder}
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
          {mode}
          {voiceActive ? (
            <>
              <button
                key="mic"
                type="button"
                className="wsp-composer-mute"
                aria-label="Mute microphone"
                aria-pressed={voiceMuted}
                title={voiceMuted ? 'Unmute microphone' : 'Mute microphone'}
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
                aria-label={dictating ? 'Stop dictation' : 'Start dictation'}
                title={dictating ? 'Stop dictation' : 'Start dictation'}
                aria-pressed={dictating}
                disabled={disabled || (busy && !dictating)}
                onClick={() => {
                  setNotice(
                    speechSupported
                      ? ''
                      : 'Dictation is unavailable in this browser. You can keep typing.',
                  )
                  if (speechSupported) onDictate()
                }}
              >
                <Mic size={20} aria-hidden="true" />
              </button>
              {onVoice && (
                <button
                  key="voice"
                  type="button"
                  aria-label="Start voice conversation"
                  title="Start voice conversation"
                  disabled={disabled || busy}
                  onClick={() => {
                    const available = speechSupported && voiceSupported
                    setNotice(
                      available ? '' : 'Voice is unavailable in this browser. You can keep typing.',
                    )
                    if (available) onVoice()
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
                disabled={disabled || busy || !value.trim()}
              >
                <ArrowUp size={20} aria-hidden="true" />
              </button>
            </>
          )}
        </div>
      </form>
    </div>
  )
}

// The calm "working on it" mark in every AI conversation: three dots that fade in turn (still
// under reduced motion). `children` is visible text; otherwise `label` is read to screen readers.
export function Typing({ label, children }: { label: string; children?: ReactNode }) {
  return (
    <p className="flex items-center gap-2 py-2 text-[13.5px] text-muted" aria-label={label}>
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
// the mic until the next reply. Plain dictation (voice off) never sends an unfinished draft.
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
  const live = useRef(false)
  const mutedRef = useRef(false)
  const playback = useRef(0)
  const speakReply = (text: string) => {
    if (!live.current) return
    const turn = ++playback.current
    speech.stop()
    voice.say(text, () => {
      if (turn === playback.current && live.current && !mutedRef.current) speech.start(draft)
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
  return {
    speech,
    voiceActive: enabled,
    voiceMuted: muted,
    onVoice: () => {
      live.current = true
      setEnabled(true)
      speakReply(reply)
    },
    onEndVoice: end,
    onMuteVoice: () => {
      mutedRef.current = !mutedRef.current
      setMuted(mutedRef.current)
      if (mutedRef.current) stopListening()
      else if (!voice.speaking) speech.start(draft)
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
      speech.stop()
      voice.hush()
      speech.setTranscript('')
    },
  }
}
