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
  voicePaused = false,
  onPauseVoice,
  onEndVoice,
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
  onVoice: () => void
  actions: Action[]
  error?: string | null
  voiceActive?: boolean
  voicePaused?: boolean
  onPauseVoice?: () => void
  onEndVoice?: () => void
}) {
  const [notice, setNotice] = useState('')
  const menu = useRef<HTMLDetailsElement>(null)
  const statusId = useId()
  const send = () => {
    if (!disabled && !busy && value.trim()) onSend()
  }
  return (
    <div className="wsp-composer-wrap">
      {(notice || error || dictating || voiceActive) && (
        <div id={statusId} className="wsp-composer-status" role="status">
          <span>
            {error ||
              notice ||
              (voiceActive
                ? voicePaused
                  ? 'Voice paused'
                  : 'Voice on · Send when ready'
                : 'Dictating · Stop to edit')}
          </span>
          {voiceActive && (
            <>
              <button
                type="button"
                onClick={onPauseVoice}
                aria-label={voicePaused ? 'Resume voice' : 'Mute voice'}
              >
                {voicePaused ? <Mic size={18} /> : <MicOff size={18} />}
              </button>
              <button type="button" onClick={onEndVoice} aria-label="End voice">
                <X size={18} />
              </button>
            </>
          )}
        </div>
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
          aria-describedby={notice || error || dictating || voiceActive ? statusId : undefined}
          rows={1}
          value={value}
          readOnly={dictating}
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
        <div className="wsp-composer-controls">
          <button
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
          <button
            type="button"
            aria-label={voiceActive ? 'End voice conversation' : 'Start voice conversation'}
            title={voiceActive ? 'End voice conversation' : 'Start voice conversation'}
            aria-pressed={voiceActive}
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
          <button
            type="submit"
            className="wsp-composer-send"
            aria-label="Send"
            disabled={disabled || busy || !value.trim()}
          >
            <ArrowUp size={20} aria-hidden="true" />
          </button>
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

// Study and setup use an explicit send in voice mode; dictation never sends an unfinished draft.
export function useConversationVoice(
  draft: string,
  setDraft: (value: string) => void,
  reply: string,
  active = true,
) {
  const speech = useSpeech()
  const voice = useVoice()
  const [enabled, setEnabled] = useState(false)
  const [paused, setPaused] = useState(false)
  const live = useRef(false)
  const pausedRef = useRef(false)
  const playback = useRef(0)
  const readReply = useEffectEvent((text: string) => {
    if (!live.current || pausedRef.current) return
    const turn = ++playback.current
    speech.stop()
    voice.say(text, () => {
      if (turn === playback.current && live.current && !pausedRef.current) speech.start(draft)
    })
  })
  const stop = () => {
    playback.current++
    if (speech.listening) setDraft(speech.transcript)
    speech.stop()
    voice.hush()
  }
  const end = () => {
    live.current = false
    stop()
    setEnabled(false)
    setPaused(false)
    pausedRef.current = false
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
    voicePaused: paused,
    onVoice: () => {
      if (enabled) return end()
      live.current = true
      setEnabled(true)
      readReply(reply)
    },
    onEndVoice: end,
    onPauseVoice: () => {
      pausedRef.current = !pausedRef.current
      setPaused(pausedRef.current)
      if (pausedRef.current) stop()
      else speech.start(draft)
    },
    onDictate: () => {
      playback.current++
      if (enabled) {
        pausedRef.current = speech.listening
        setPaused(speech.listening)
      }
      if (speech.listening) stop()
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
