import {
  ClipboardList,
  GraduationCap,
  Paperclip,
  Target,
  UsersRound,
  X,
  type LucideIcon,
} from 'lucide-react'
import { lazy, Suspense, useEffect, useId, useRef, useState, type ReactNode } from 'react'
import { AIComposer, attachQuestion } from '@/components/shared/AIComposer'
import { LiveVoiceView } from '@/components/shared/LiveVoice'
import { shown, useLiveComposer } from '@/lib/liveVoice'
import { CoachMark } from '@/components/shared/CoachMark'
import { RolePicker } from '@/components/shared/RolePicker'
import { Skeleton } from '@/components/shared/Skeleton'
import { matchingLessons } from '@/data/sessions'
import {
  addCoachFiles,
  COACH_FILE_ACCEPT,
  openCoach,
  TOO_LARGE,
  tooLarge,
  type CoachFile,
} from '@/lib/coachBridge'
import {
  COACH_MODES,
  coachTab,
  goTo,
  openMockSetup,
  sessionType,
  type CoachTab,
  type SessionType,
} from '@/lib/coachMode'
import { useRole } from '@/lib/role'
import { useSpeech } from '@/lib/speech'
import { CoachSwitch } from './CoachSwitch'
import { SessionPicker } from './ModePicker'

// Sessions' short list reads the mock interviews' data, so it loads when Sessions opens.
const JumpBackIn = lazy(() => import('./SessionLists').then((m) => ({ default: m.JumpBackIn })))

// The AI Coach start screen (/coach), laid out like a chat app's: the title, a small Chat |
// Sessions switch and the role on top; the greeting in the middle; a short list of actions just
// above the composer, which sits at the bottom where it stays in a conversation.
//   Chat: the general Coach. Sending, or a starter, opens the embedded Coach with that message.
//   Its voice button opens a GPT-Live voice view in place (the orb, then the live transcript, above
//   the same composer); DeepSeek answers through the Coach, as in a typed chat.
//   Sessions: structured practice; the composer's picker chooses Study (sending opens the best
//   matching session) or Mock interview (sending starts setup with it as the first message).
export function CoachStart({ onOpenLesson }: { onOpenLesson: (id: string) => void }) {
  const [tab, setTab] = useState<CoachTab>(coachTab.get)
  const [type, setType] = useState<SessionType>(sessionType.get)
  const [draft, setDraft] = useState('')
  const [notice, setNotice] = useState('')
  // Files from Add files, sent with the next Chat message (the Coach attaches them to it).
  const [files, setFiles] = useState<CoachFile[]>([])
  const picker = useRef<HTMLInputElement>(null)
  // The action rows rise in once, on the first view; after that a switch only crossfades the list.
  const [rise, setRise] = useState(true)
  const speech = useSpeech()
  const live = useLiveComposer('chat')
  const talking = tab === 'chat' && live.voiceActive
  const said = useRef<HTMLOListElement>(null)
  useEffect(() => {
    if (said.current) said.current.scrollTop = said.current.scrollHeight
  }, [live.snapshot.transcript])
  const role = useRole()
  const field = useRef<HTMLTextAreaElement>(null)
  const panelId = useId()
  const mode = tab === 'chat' ? 'ask' : type
  const m = COACH_MODES[mode]
  const text = (speech.listening ? speech.transcript : draft).trim()

  const showTab = (next: CoachTab) => {
    live.onEndVoice()
    setTab(next)
    coachTab.set(next)
    setNotice('')
  }
  const pick = (next: SessionType) => {
    setType(next)
    sessionType.set(next)
    setNotice('')
  }
  const ask = (message: string) => openCoach({ kind: 'ask', text: message })
  const send = () => {
    speech.stop()
    if (talking) {
      live.send(text)
      return setDraft('')
    }
    if (mode === 'ask') {
      if (tooLarge(text, files)) return setNotice(TOO_LARGE)
      openCoach({ kind: 'ask', text, ...(files.length > 0 && { files }) })
      return setFiles([])
    }
    if (mode === 'mock') return openMockSetup(undefined, text)
    const best = matchingLessons(text)[0]
    if (best) onOpenLesson(best.id)
    else setNotice(`No study session matches “${text}”. Try another topic, or see all sessions.`)
  }
  // The embedded Coach's own starters; its mock drill is the structured Mock interview here, so
  // that one switches to Sessions with Mock interview picked and moves focus to the field.
  function mockDrill() {
    pick('mock')
    showTab('sessions')
    field.current?.focus()
  }

  return (
    <div className="coach-start">
      <header className="coach-start-head">
        <h1 className="flex items-center gap-3">
          <CoachMark />
          AI Coach
        </h1>
        <CoachSwitch value={tab} onChange={showTab} panelId={panelId} />
        <RolePicker />
      </header>
      <div id={panelId} role="tabpanel" aria-label={m.name} className="coach-start-body">
        {talking ? (
          <LiveVoiceView voice={live.voice} snapshot={live.snapshot} caption={false} />
        ) : (
          // Keyed on the mode, so the copy fades in again when it changes (as does the list).
          <div key={mode} className="coach-start-intro enter-fade">
            <h2>{m.heading}</h2>
            <p>{m.sub(role)}</p>
          </div>
        )}
        <div
          className="coach-start-dock"
          data-rise={rise || undefined}
          onAnimationEnd={(e) =>
            !e.currentTarget.getAnimations?.({ subtree: true }).length && setRise(false)
          }
        >
          {talking ? (
            <ol ref={said} aria-label="Voice transcript" className="coach-voice-transcript">
              {live.snapshot.transcript.map((t, i) => (
                <li
                  key={i}
                  className="wsp-conversation-message enter-message"
                  data-speaker={t.role === 'user' ? 'student' : 'coach'}
                >
                  {shown(t.text)}
                </li>
              ))}
            </ol>
          ) : tab === 'chat' ? (
            <ActionList title="Suggestions" hideTitle>
              <ActionRow
                icon={ClipboardList}
                title="Build a prep plan"
                onClick={() => ask(`Build a ${role} interview preparation plan.`)}
              />
              <ActionRow
                icon={Target}
                title="Quiz a weak area"
                onClick={() => ask('Quiz a weak area')}
              />
              <ActionRow icon={UsersRound} title="Run a mock drill" onClick={mockDrill} />
            </ActionList>
          ) : (
            <div>
              <Suspense
                fallback={
                  <Skeleton
                    label="Loading sessions"
                    bars={['ml-3.5 h-4 w-28', 'mt-2 h-12', 'mt-1 h-12', 'mt-1 h-12']}
                    className="mb-2.5"
                  />
                }
              >
                <JumpBackIn key={type} type={type} query={text} onOpenLesson={onOpenLesson} />
              </Suspense>
            </div>
          )}
          <AIComposer
            inputRef={field}
            label={`${m.name} message`}
            placeholder={m.placeholder}
            value={speech.listening ? speech.transcript : draft}
            onChange={(value) => {
              setDraft(value)
              setNotice('')
            }}
            onSend={send}
            dictating={speech.listening}
            voiceActive={talking}
            voiceMicOff={live.voiceMicOff}
            voiceReady={live.voiceReady}
            onMuteVoice={live.onMuteVoice}
            onEndVoice={live.onEndVoice}
            onVoice={
              tab === 'chat'
                ? () => {
                    speech.stop()
                    live.start()
                  }
                : undefined
            }
            onDictate={() => {
              if (speech.listening) {
                speech.stop()
                setDraft(speech.transcript)
              } else speech.start(draft)
            }}
            error={(tab === 'chat' && live.status) || notice || speech.error}
            actions={
              tab === 'chat'
                ? [
                    {
                      icon: Paperclip,
                      label: 'Add files',
                      detail: 'Upload from computer',
                      onClick: () => picker.current?.click(),
                    },
                    attachQuestion(() => openCoach({ kind: 'attach' })),
                  ]
                : [
                    {
                      icon: GraduationCap,
                      label: 'See all sessions',
                      onClick: () => goTo('/sessions'),
                    },
                    {
                      icon: UsersRound,
                      label: 'Browse all interviews',
                      onClick: () => goTo('/mock-interviews'),
                    },
                  ]
            }
            attachment={
              tab === 'chat' &&
              files.length > 0 && (
                <ul className="wsp-composer-files" aria-label="Attached files">
                  {files.map((file) => (
                    <li key={`${file.name}:${file.size}`} className="wsp-composer-chip">
                      <span>{file.name}</span>
                      <button
                        type="button"
                        aria-label={`Remove ${file.name}`}
                        title={`Remove ${file.name}`}
                        onClick={() => {
                          setFiles((all) => all.filter((f) => f !== file))
                          setNotice('')
                          field.current?.focus()
                        }}
                      >
                        <X size={16} aria-hidden="true" />
                      </button>
                    </li>
                  ))}
                </ul>
              )
            }
            mode={tab === 'sessions' ? <SessionPicker value={type} onChange={pick} /> : undefined}
          />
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
              if (typeof next === 'string') return setNotice(next)
              setFiles(next)
              setNotice('')
              field.current?.focus()
            }}
          />
          <p className="coach-start-note">
            {tab === 'chat'
              ? 'Coach can make mistakes. Check important figures.'
              : 'Your progress saves as you go.'}
          </p>
        </div>
      </div>
    </div>
  )
}

// A short list of actions above the composer, like a chat app's starters.
export function ActionList({
  title,
  hideTitle = false,
  action,
  children,
}: {
  title: string
  // Named for screen readers only, when the rows speak for themselves.
  hideTitle?: boolean
  action?: ReactNode
  children: ReactNode
}) {
  const id = useId()
  return (
    <section className="coach-actions enter-fade" aria-labelledby={id}>
      <div className="coach-actions-head">
        <h2 id={id} className={hideTitle ? 'sr-only' : undefined}>
          {title}
        </h2>
        {action}
      </div>
      <ul>{children}</ul>
    </section>
  )
}

// One action: a small icon in a Bankers' Green Soft square, the title, and a meta line under it
// (green for a suggestion, muted for work in progress).
export function ActionRow({
  icon: Icon,
  title,
  meta,
  suggestion = false,
  onClick,
}: {
  icon: LucideIcon
  title: string
  meta?: string
  suggestion?: boolean
  onClick: () => void
}) {
  return (
    <li>
      <button type="button" className="coach-action" onClick={onClick}>
        <span className="coach-action-icon">
          <Icon className="size-4" strokeWidth={2} aria-hidden="true" />
        </span>
        <span className="min-w-0 flex-1">
          <span className="block truncate">{title}</span>
          {meta && (
            <span className="coach-action-meta" data-suggestion={suggestion || undefined}>
              {meta}
            </span>
          )}
        </span>
      </button>
    </li>
  )
}
