import { ClipboardList, Clock, FileText, Target, UsersRound, type LucideIcon } from 'lucide-react'
import { lazy, Suspense, useEffect, useId, useRef, useState, type ReactNode } from 'react'
import { AIComposer, attachQuestion, useComposerFiles } from '@/components/shared/AIComposer'
import { LiveVoiceView } from '@/components/shared/LiveVoice'
import { shown, useLiveComposer } from '@/lib/liveVoice'
import { CoachMark } from '@/components/shared/CoachMark'
import { RolePicker } from '@/components/shared/RolePicker'
import { matchingLessons } from '@/data/sessions'
import { openCoach, TOO_LARGE, tooLarge } from '@/lib/coachBridge'
import {
  COACH_MODES,
  coachTab,
  goTo,
  openMockSetup,
  openStudy,
  sessionType,
  type Attached,
  type CoachTab,
  type SessionType,
} from '@/lib/coachMode'
import { COACH_START_DRAFT, useComposerDraft } from '@/lib/composerDraft'
import { useRole } from '@/lib/role'
import { navigate } from '@/lib/router'
import { useSpeech } from '@/lib/speech'
import { CoachSwitch } from './CoachSwitch'
import { SessionPicker } from './ModePicker'

// Sessions' short list reads the mock interviews' data, so it loads when Sessions opens.
const JumpBackIn = lazy(() => import('./SessionLists').then((m) => ({ default: m.JumpBackIn })))
const QuestionPopover = lazy(() =>
  import('../session/QuestionPicker').then((m) => ({ default: m.QuestionPopover })),
)
const ResumePopover = lazy(() =>
  import('./ResumePicker').then((m) => ({ default: m.ResumePopover })),
)
const AttachedQuestion = lazy(() =>
  import('../session/QuestionPicker').then((m) => ({ default: m.AttachedQuestion })),
)

// The AI Coach start screen (/coach), laid out like a chat app's: the title, a small Chat |
// Sessions switch and the role on top; then the greeting with a short list of actions under it,
// and the composer (at the bottom on phones, where it stays in a conversation).
//   Chat: the general Coach. Sending, or a starter, opens the embedded Coach with that message.
//   The + menu's Attach question (here and in Study) puts a bank question on the composer, as the
//   Coach's own composer shows one; sent alone it opens the Coach's chat about that question, and
//   with words it goes as their first line.
//   Its voice button opens a GPT-Live voice view in place (the orb, then the live transcript, above
//   the same composer); DeepSeek answers through the Coach, as in a typed chat.
//   Sessions: structured practice; the composer's picker chooses Study (sending opens the best
//   matching session, or the attached question's; with files or a question added, as a new
//   conversation that starts with the message and them; with no session to match, the Coach's
//   chat answers it) or Mock interview (sending starts setup with it as the first message; its voice
//   button starts setup in voice, with the message if one is typed). Study's voice button opens
//   the matching session in voice (with the message as its first turn, if one is typed), and
//   otherwise talks with the Coach in place, as Chat's does: voice is just another way to talk.
export function CoachStart({ onOpenLesson }: { onOpenLesson: (id: string) => void }) {
  const [tab, setTab] = useState<CoachTab>(coachTab.get)
  const [type, setType] = useState<SessionType>(sessionType.get)
  // Kept for the tab, so leaving the page and coming back finds the message; sending clears it.
  const [draft, setDraft] = useComposerDraft(COACH_START_DRAFT)
  const [notice, setNotice] = useState('')
  // The picker open over the composer: Attach question's or Attach your resume's
  const [picking, setPicking] = useState<'question' | 'resume' | null>(null)
  const [attached, setAttached] = useState<Attached | null>(null)
  // The action rows rise in once, on the first view; after that a switch only crossfades the list.
  const [rise, setRise] = useState(true)
  const speech = useSpeech()
  const live = useLiveComposer('chat')
  // The tab voice started in shows it; switching away ends it.
  const [voiceIn, setVoiceIn] = useState<CoachTab>('chat')
  const talking = live.voiceActive && tab === voiceIn
  const talk = (opening = '') => {
    setVoiceIn(tab)
    live.start(opening)
  }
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
  // Files from Add files, sent with the next Chat or Study message. Mock has no use for them, so
  // there they stay staged but hidden.
  const staged = useComposerFiles(text, setNotice, field)
  const { files } = staged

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
    speech.abort()
    // Typed while voice is still connecting, it goes in writing instead.
    if (talking && live.send(text)) return setDraft('')
    if (mode === 'ask') {
      if (attached && !text && files.length === 0) {
        openCoach({ kind: 'question', id: attached.question.id, answerShown: attached.shown })
        return setAttached(null)
      }
      const message = [attached && `${attached.question.number} · ${attached.question.q}`, text]
        .filter(Boolean)
        .join('\n\n')
      if (tooLarge(message, files)) return setNotice(TOO_LARGE)
      openCoach({ kind: 'ask', text: message, ...(files.length > 0 && { files }) })
      setDraft('')
      setAttached(null)
      return staged.clear()
    }
    if (mode === 'mock') {
      setDraft('')
      return openMockSetup(undefined, text)
    }
    study()
  }
  // Study: the best matching session, or the attached question's. In voice it opens talking, with
  // anything typed (or added) as its first turn.
  function study(voice = false) {
    const lesson = attached?.question.lesson ?? matchingLessons(text)[0]?.id
    if (!lesson) {
      if (voice) return talk(text)
      if (!text) return setNotice('Type a topic to study, or pick a session above.')
      if (tooLarge(text, files)) return setNotice(TOO_LARGE)
      openCoach({ kind: 'ask', text, ...(files.length > 0 && { files }) })
      setDraft('')
      return staged.clear()
    }
    if (files.length === 0 && !attached && !(voice && text)) {
      if (!voice) {
        setDraft('')
        return onOpenLesson(lesson)
      }
      return navigate(`/sessions/${lesson}`, { state: { voice } })
    }
    if (tooLarge(text, files)) return setNotice(TOO_LARGE)
    openStudy(lesson, text, files, attached, voice)
    setDraft('')
    setAttached(null)
    staged.clear()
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
          <div
            className="coach-start-intro"
            data-rise={rise || undefined}
            onAnimationEnd={(e) =>
              !e.currentTarget.getAnimations?.({ subtree: true }).length && setRise(false)
            }
          >
            {/* Keyed on the mode, so the copy fades in again when it changes (as does the list). */}
            <div key={mode} className="coach-start-greeting enter-fade">
              <h2>{m.heading}</h2>
            </div>
            {tab === 'chat' ? (
              <ActionList title="Suggestions" hideTitle>
                <ActionRow
                  icon={ClipboardList}
                  title="Build a prep plan"
                  onClick={() => ask(`Build my ${role} interview prep plan.`)}
                />
                <ActionRow
                  icon={Target}
                  title="Quiz a weak area"
                  onClick={() => ask('Quiz a weak area')}
                />
                <ActionRow icon={UsersRound} title="Run a mock interview" onClick={mockDrill} />
              </ActionList>
            ) : (
              <div>
                <Suspense fallback={null}>
                  {/* While dictating, the list waits for the words to settle. */}
                  <JumpBackIn
                    key={type}
                    type={type}
                    query={speech.listening ? draft.trim() : text}
                    onOpenLesson={onOpenLesson}
                  />
                </Suspense>
              </div>
            )}
          </div>
        )}
        <div className="coach-start-dock">
          {talking && (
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
          )}
          <AIComposer
            inputRef={field}
            label={`${m.name} message`}
            placeholder={attached && mode !== 'mock' ? 'Ask about this question' : m.placeholder}
            value={speech.listening ? speech.transcript : draft}
            onChange={(value) => {
              // Cancel puts the draft back: words still on their way must not overwrite it.
              if (speech.listening) speech.abort()
              setDraft(value)
              setNotice('')
            }}
            onSend={send}
            dictating={speech.listening}
            transcribing={speech.transcribing}
            voiceActive={talking}
            voiceMicOff={live.voiceMicOff}
            // Mock's voice is the setup's (browser speech in and out): the composer's default.
            voiceReady={mode === 'mock' ? undefined : live.voiceReady}
            onMuteVoice={live.onMuteVoice}
            onEndVoice={live.onEndVoice}
            onVoice={() => {
              speech.abort()
              if (mode === 'ask') talk()
              else if (mode === 'study') study(true)
              else {
                setDraft('')
                openMockSetup(undefined, text || undefined, true)
              }
            }}
            onDictate={() => {
              if (speech.listening) void speech.stop().then(setDraft)
              else speech.start(draft)
            }}
            error={(!speech.listening && live.status) || notice || speech.error}
            // Study's sessions are all one "See all" away above the list; Mock's library isn't.
            actions={
              mode !== 'mock'
                ? [
                    staged.action,
                    ...(mode === 'ask'
                      ? [
                          {
                            icon: FileText,
                            label: 'Attach your resume',
                            detail: 'From Resume Builder',
                            onClick: () => setPicking('resume'),
                          },
                        ]
                      : []),
                    attachQuestion(() => setPicking('question')),
                  ]
                : [
                    {
                      icon: UsersRound,
                      label: 'Browse all interviews',
                      onClick: () => goTo('/mock-interviews'),
                    },
                  ]
            }
            attachment={
              mode !== 'mock' &&
              (attached || staged.chips) && (
                <>
                  {attached && (
                    <Suspense fallback={null}>
                      <AttachedQuestion
                        question={attached.question}
                        open={attached.open}
                        onToggle={() =>
                          setAttached({ ...attached, open: !attached.open, shown: true })
                        }
                        onRemove={() => {
                          setAttached(null)
                          field.current?.focus()
                        }}
                      />
                    </Suspense>
                  )}
                  {staged.chips}
                </>
              )
            }
            sendEmpty={mode === 'ask' && !!attached}
            popover={
              picking && (
                <Suspense fallback={null}>
                  {picking === 'question' ? (
                    <QuestionPopover
                      onClose={(picked) => {
                        setPicking(null)
                        if (!picked) return
                        setAttached({ question: picked, open: false, shown: false })
                        field.current?.focus()
                      }}
                    />
                  ) : (
                    <ResumePopover
                      onClose={(picked) => {
                        setPicking(null)
                        if (picked) void staged.attachResume(picked)
                      }}
                    />
                  )}
                </Suspense>
              )
            }
            mode={
              tab === 'sessions' ? (
                <SessionPicker
                  value={type}
                  onChange={(next) => {
                    if (next !== 'ask') return pick(next)
                    showTab('chat')
                    field.current?.focus()
                  }}
                />
              ) : undefined
            }
          />
          {staged.input}
          <p className="coach-start-note">
            AI Coach can make mistakes. Double-check important answers.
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
  children,
}: {
  title: string
  // Named for screen readers only, when the rows speak for themselves.
  hideTitle?: boolean
  children: ReactNode
}) {
  const id = useId()
  return (
    <section className="coach-actions enter-fade" aria-labelledby={id}>
      <div className="coach-actions-head">
        <h2 id={id} className={hideTitle ? 'sr-only' : undefined}>
          {title}
        </h2>
      </div>
      <ul>{children}</ul>
    </section>
  )
}

// One action: a small muted icon and the title, which wraps rather than cuts. A mock suggestion adds
// its length with a clock. `hidden` is said to screen readers only (where it stands, and when).
// `end` sits at the row's right end (a list's See all, on its first row, so the list keeps the same
// height as one without it).
export function ActionRow({
  icon: Icon,
  title,
  time,
  hidden,
  end,
  onClick,
}: {
  icon: LucideIcon
  title: string
  time?: string
  hidden?: string
  end?: ReactNode
  onClick: () => void
}) {
  return (
    <li className={end ? 'flex items-center gap-2' : undefined}>
      <button type="button" className="coach-action" onClick={onClick}>
        <span className="coach-action-icon">
          <Icon className="size-[18px]" strokeWidth={2} aria-hidden="true" />
        </span>
        <span className="min-w-0 flex-1">
          <span className="block">{title}</span>
          {time && (
            <span className="coach-action-meta">
              <Clock className="size-3.5" strokeWidth={2} aria-hidden="true" />
              {time}
            </span>
          )}
          {hidden && <span className="sr-only">, {hidden}</span>}
        </span>
      </button>
      {end}
    </li>
  )
}
