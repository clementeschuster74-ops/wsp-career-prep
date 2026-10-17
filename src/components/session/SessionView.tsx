import { ArrowRight, Check, LoaderCircle } from 'lucide-react'
import { lazy, Suspense, useEffect, useEffectEvent, useRef, useState } from 'react'
import type { Question } from '@/data/questions'
import type { Attached } from '@/lib/coachMode'
import {
  conversationById,
  progressWriteGuard,
  conversationsFor,
  conversationToResume,
  newConversation,
  recordSessionConcept,
  saveConversation,
  useProgress,
} from '@/data/progress'
import { currentUrl, historyState, navigate } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { useRole } from '@/lib/role'
import { drillQuestions, drillUrl, tierStart } from '@/data/drillOrder'
import { conceptItem, syllabusFor } from '@/data/syllabus'
import {
  TUTOR_OFFLINE,
  findLesson,
  message,
  openSession,
  type Message,
  type SessionPlan,
  type SessionRef,
} from '@/data/sessions'
import { TOO_LARGE, tooLarge, type CoachFile } from '@/lib/coachBridge'
import { aiSession } from '@/lib/sessionAI'
import { cn, midSentence } from '@/lib/utils'
import { useComposerDraft } from '@/lib/composerDraft'
import { useSpeech } from '@/lib/speech'
import { AIComposer, Typing, attachQuestion, useComposerFiles } from '../shared/AIComposer'
import { useLiveComposer } from '@/lib/liveVoice'
import { Breadcrumb } from '../shared/Breadcrumb'
import { secondaryButton } from '../shared/buttons'
import { ModeLabel } from '../coach/ModePicker'
import { SessionRail, SessionSheetButton } from './SessionRail'

// The picker reads the whole Question Bank, so it loads when first opened.
const QuestionPicker = lazy(() => import('./QuestionPicker'))
const AttachedQuestion = lazy(() =>
  import('./QuestionPicker').then((m) => ({ default: m.AttachedQuestion })),
)

const BUILD_STEPS = [
  'Understanding your question',
  'Finding related curriculum',
  'Drafting a session plan',
]
const BUILD_STEP_MS = 650

// A study session. With AI set up and a syllabus for the session, a tutor works through its
// concepts one at a time (server/session.ts), and each concept's quick check is saved as
// understood or shaky. The concepts aren't shown; the tutor says what the session covers. Otherwise the coach answers from a
// scripted list. `focus` is a concept to start with (from Focus Areas): the session goes straight
// to that weak spot before the rest of what it covers. `from` is a question just drilled.
//
// Each time the student studies a session is a conversation, saved as it goes (data/progress):
// opening the session resumes the latest unfinished one, `conversation` picks one (or "new"), and
// coming from the Report Card or a drill always starts a new one. New conversation (in "In this
// session") begins a new one, keeping how each concept stands; earlier ones stay saved and reopen
// from the rail, the sidebar's history and its search, and Progress's Recent activity. The
// composer's + attaches a question from the bank, or text files, to the next turn. A first message
// (files, and an attached question) from the AI Coach start screen opens a new conversation in place of the tutor's
// opening (coachMode's openStudy).
//
// The tutor opens by saying what the session covers and what the student's drills show about its
// concepts (none drilled yet, which need work, or all solid, plus what a drill it came from
// missed), then asks where to start rather than diving in.
//
// Voice is GPT-Live: it listens and speaks, and each spoken turn runs through `respond`, the same
// tutor turn a typed message takes, so it's saved in the same conversation.
export function SessionView({
  session,
  focus,
  from,
  conversation,
  at,
  onOpenConversation,
  onOpenLesson,
}: {
  session: SessionRef
  focus?: string
  from?: string
  conversation?: string
  // A message to open at (from search): scrolled to and highlighted until the student replies.
  at?: number
  onOpenConversation?: (id: string) => void
  onOpenLesson: (lessonId: string) => void
}) {
  const [{ title, plan, messages: opening }] = useState(() => openSession(session))
  const lessonId = session.kind === 'lesson' ? session.lessonId : null
  const found = lessonId ? findLesson(lessonId) : null
  const lesson = found?.lesson
  const syllabus = lessonId ? syllabusFor(lessonId) : []
  // From Focus Areas, `focus` is a concept id (older links carried its title).
  const focusItem = focus ? conceptItem(focus) : null
  const focusTitle = focusItem?.title ?? focus
  const checklist = [
    ...(focusItem && !syllabus.some((s) => s.id === focusItem.id) ? [focusItem] : []),
    ...syllabus,
  ]
  const tutored = checklist.length > 0
  const progress = useProgress()
  // The topic's own questions, as a sealed drill that returns here
  const role = useRole()
  const prep = found ? drillQuestions(role, found.chapter, found.lesson.id) : []
  const status = Object.fromEntries(
    Object.entries((lessonId && progress.sessions[lessonId]) || {}).map(([id, v]) => [
      id,
      v.status,
    ]),
  )
  // The conversation: one picked, the latest unfinished one, or a new one.
  const [resumed] = useState(() => {
    if (!lessonId || !tutored) return undefined
    if (conversation && conversation !== 'new') return conversationById(conversation)
    return conversation === 'new' || focus || from ? undefined : conversationToResume(lessonId)
  })
  const [conversationState, setConversationState] = useState(() => {
    const { id, startedAt } = resumed ?? newConversation()
    return { id, startedAt, valid: progressWriteGuard(id), firstMessage: 0 }
  })
  const { id: convoId, startedAt, valid: conversationValid, firstMessage } = conversationState
  // Read once; the first save drops it from the history entry, and a reload resumes by its id.
  const [handoff] = useState(() => {
    const state = historyState()
    return !resumed && typeof state?.message === 'string'
      ? {
          message: state.message,
          files: (state.files as CoachFile[] | undefined) ?? [],
          attached: (state.attached as Attached | undefined) ?? null,
        }
      : null
  })
  // Saved once the student says something (just opening a session isn't a conversation yet).
  const started = useRef(!!resumed)
  const [covered, setCovered] = useState<string[]>(resumed?.covered ?? [])
  // A new conversation starts on the focus, else the first concept not yet understood; the
  // tutor's opening only suggests where to go, so the student's answer is what moves it.
  // Tutor replies spent on the current concept, so a tutor going in circles is told to move on.
  const onCurrent = useRef(0)
  const [current, setCurrent] = useState<string | null>(
    () =>
      resumed?.current ??
      focusItem?.id ??
      checklist.find((i) => status[i.id] !== 'understood')?.id ??
      null,
  )
  const initial = focusTitle
    ? [
        message(
          'coach',
          `Let's start with ${midSentence(focusTitle)}, since that's what's been tripping you up. Once you've got it, we can keep going with the rest of this session, or you can test yourself on it from the Report Card.`,
        ),
        ...opening,
      ]
    : opening
  // A just-built custom session plays a short "building" step before the plan and first question.
  const [buildStep, setBuildStep] = useState(
    session.kind === 'custom' && session.fresh ? 0 : BUILD_STEPS.length,
  )
  const building = buildStep < BUILD_STEPS.length
  // A tutor writes the opening, so until it lands there's only the typing mark (the scripted
  // opener is its fallback, never shown above it).
  const opensWithTutor = !resumed && (!!handoff || tutored)
  const [messages, setMessages] = useState<Message[]>(() =>
    resumed ? resumed.messages.map((m) => message(m.from, m.text)) : opensWithTutor ? [] : initial,
  )
  const [draft, setDraft] = useComposerDraft(
    `study:${lessonId ?? (session.kind === 'custom' ? session.session.id : '')}:${conversation ?? resumed?.id ?? 'new'}:${focus ?? ''}:${from ?? ''}`,
  )
  // Messages fade in as they arrive (as in a drill); a resumed conversation opens as it stands.
  const [opened] = useState(() => new Set(messages.map((m) => m.id)))
  const arrived = (id: string) => !opened.has(id) && 'enter-message'
  const [typing, setTyping] = useState(opensWithTutor)
  const busy = useRef(false)
  const lifetime = useRef<AbortController | null>(null)
  useEffect(() => {
    const controller = new AbortController()
    lifetime.current = controller
    return () => controller.abort()
  }, [])
  const [picking, setPicking] = useState(false)
  const [attached, setAttached] = useState<Attached | null>(null)
  const [notice, setNotice] = useState('')
  const endRef = useRef<HTMLDivElement>(null)
  const inputRef = useRef<HTMLTextAreaElement>(null)
  const speech = useSpeech()
  const live = useLiveComposer('study', (said) => respond(said))
  const shown = speech.listening ? speech.transcript : draft
  const staged = useComposerFiles(shown, setNotice, inputRef)
  const canSend = shown.trim().length > 0 && !typing && !building
  const lastCoach = () => messages.findLast((m) => m.from === 'coach')?.text

  // Voice asked for on the AI Coach start screen comes on once the opening (or the reply to the
  // first message) is in, and leaves the history entry, so a reload or Back doesn't open the mic.
  const [voiceAsked] = useState(() => historyState()?.voice === true)
  const voiceStarted = useRef(false)
  const startVoice = useEffectEvent(() => {
    voiceStarted.current = true
    window.history.replaceState({ ...historyState(), voice: undefined }, '')
    if (live.voiceReady) live.start(lastCoach())
  })
  useEffect(() => {
    if (voiceAsked && !voiceStarted.current && !typing && !building) startVoice()
  }, [voiceAsked, typing, building])

  useEffect(() => {
    if (!building) return
    const t = window.setTimeout(() => setBuildStep((n) => n + 1), BUILD_STEP_MS)
    return () => window.clearTimeout(t)
  }, [building, buildStep])

  useEffect(() => {
    if (!building) inputRef.current?.focus()
  }, [building])

  const [highlight, setHighlight] = useState(at)
  const openAt = useRef(at)
  useEffect(() => {
    // Opened at a message: show it once, then follow the conversation as usual
    if (openAt.current !== undefined) {
      document.querySelector(`[data-at="${openAt.current}"]`)?.scrollIntoView?.({ block: 'center' })
      openAt.current = undefined
      return
    }
    endRef.current?.scrollIntoView?.({ behavior: 'smooth', block: 'end' })
  }, [messages, typing, buildStep])

  // What the student's drills say about this session's concepts (and the drill it came from),
  // worked out once when it opens. The questions load on demand, as they do for the Question Bank.
  const record = useRef<Awaited<ReturnType<typeof drillRecord>> | null>(null)
  const drillRecord = async () => {
    const [{ conceptRecords }, { questionByNumber }, { outOf10 }] = await Promise.all([
      import('@/data/focus'),
      import('@/data/questionIndex'),
      import('@/data/drill'),
    ])
    const fromQuestion = from ? questionByNumber(from) : undefined
    const last = fromQuestion && progress.drills[fromQuestion.id]?.attempts?.at(-1)
    return {
      concepts: conceptRecords(
        checklist.map((i) => i.id),
        progress.drills,
      ),
      fromDrill:
        fromQuestion && last
          ? {
              number: fromQuestion.number,
              q: fromQuestion.q,
              score: outOf10(last.points, last.helped, last.delivery),
              takeaway: last.takeaway ?? '',
            }
          : null,
    }
  }

  // One tutor turn: the reply, the concept it's on now, and any quick checks just finished. Null
  // when AI isn't available.
  const tutor = async (
    history: Message[],
    text: string,
    attachment?: Attached | null,
    files?: CoachFile[],
    context = conversationState,
    fresh = false,
  ) => {
    if (!tutored || !lesson) return null
    const valid = context.valid
    const signal = lifetime.current?.signal
    if (signal?.aborted) return null
    record.current ??= fresh ? { concepts: [], fromDrill: null } : await drillRecord()
    if (signal?.aborted) return null
    const reply = await aiSession(
      {
        lesson: { title: lesson.title, intro: lesson.intro },
        syllabus,
        status: fresh ? {} : status,
        current: fresh ? null : current,
        onCurrent: fresh ? 0 : onCurrent.current,
        focus: focusItem,
        record: record.current.concepts,
        fromDrill: record.current.fromDrill,
        history: history.map((m) => ({ from: m.from, text: m.text })),
        text,
        attached: attachment
          ? {
              number: attachment.question.number,
              q: attachment.question.q,
              a: attachment.question.a,
              answerShown: attachment.shown,
            }
          : null,
        files: files?.length ? files.map(({ name, content }) => ({ name, content })) : undefined,
      },
      signal,
    )
    if (!reply || signal?.aborted || !valid()) return null
    onCurrent.current = !fresh && reply.current === current ? onCurrent.current + 1 : 0
    if (text || history.length > 0) setCurrent(reply.current)
    for (const u of reply.updates) recordSessionConcept(lessonId!, u.concept, u.status)
    const marked = reply.updates.map((u) => u.concept)
    if (marked.length) setCovered((c) => [...c, ...marked.filter((id) => !c.includes(id))])
    return reply.reply
  }

  // Save the conversation as it goes. The first save puts its id in the URL (keeping the rest),
  // so a reload reopens this conversation.
  useEffect(() => {
    if (!lessonId || !started.current || !conversationValid()) return
    const first = !conversationById(convoId)
    saveConversation({
      id: convoId,
      lessonId,
      startedAt: startedAt,
      origin: from
        ? { kind: 'drill', number: from }
        : focus
          ? { kind: 'focus', concept: focus }
          : { kind: 'session' },
      messages: messages.slice(firstMessage).map((m) => ({ from: m.from, text: m.text })),
      current,
      covered,
    })
    if (first) {
      const url = currentUrl()
      url.searchParams.set('c', convoId)
      navigate(url.pathname + url.search, {
        replace: true,
        state: { ...historyState(), message: undefined, files: undefined, attached: undefined },
      })
    }
  }, [
    messages,
    current,
    covered,
    lessonId,
    focus,
    from,
    convoId,
    startedAt,
    conversationValid,
    firstMessage,
  ])

  // With a tutor, the session opens on its first concept (or the focus) instead of the scripted
  // opener, which stays as the fallback.
  // A resumed conversation just carries on.
  const begin = useEffectEvent(async () => {
    if (handoff) return void respond(handoff.message, handoff.attached, handoff.files)
    if (!tutored || resumed) return
    busy.current = true
    const valid = progressWriteGuard(convoId)
    try {
      const reply = await tutor([], '').catch(() => null)
      if (valid() && !lifetime.current?.signal.aborted)
        setMessages(reply ? [message('coach', reply)] : initial)
    } finally {
      busy.current = false
      if (!lifetime.current?.signal.aborted) setTyping(false)
    }
  })
  useEffect(() => {
    const t = setTimeout(begin, 0)
    return () => clearTimeout(t)
  }, [])

  // One turn, typed or spoken: saved, answered, and the reply returned (voice says it).
  async function respond(text: string, sent?: Attached | null, files: CoachFile[] = []) {
    if (busy.current || lifetime.current?.signal.aborted) return ''
    busy.current = true
    // A fresh explicit turn after reset/deletion gets its own identity and save boundary.
    // Keep the rendered transcript, but never replay or persist its invalidated prefix.
    const fresh = !conversationValid()
    const context = fresh
      ? (() => {
          const next = newConversation()
          return { ...next, valid: progressWriteGuard(next.id), firstMessage: messages.length }
        })()
      : conversationState
    if (fresh) {
      setConversationState(context)
      setCovered([])
      setCurrent(null)
      record.current = null
    }
    const valid = context.valid
    const history = messages.slice(context.firstMessage)
    started.current = true
    setHighlight(undefined)
    // An attached question and files go with this turn only; the transcript keeps which question
    // and the files' names (never their content).
    const lead = [
      sent && `${sent.question.number} · ${sent.question.q}`,
      files.length > 0 && `Attached: ${files.map((f) => f.name).join(', ')}`,
    ].filter(Boolean)
    setMessages((m) => [...m, message('student', [...lead, text].join('\n\n'))])
    setTyping(true)
    try {
      const reply =
        (await tutor(history, text, sent, files, context, fresh).catch(() => null)) ?? TUTOR_OFFLINE
      if (lifetime.current?.signal.aborted || !valid()) return ''
      setMessages((m) => [...m, message('coach', reply)])
      return reply
    } finally {
      busy.current = false
      if (!lifetime.current?.signal.aborted) setTyping(false)
    }
  }
  const send = () => {
    if (!canSend || busy.current) return
    const text = shown.trim()
    const { files } = staged
    if (tooLarge(text, files)) return setNotice(TOO_LARGE)
    speech.stop()
    speech.setTranscript('')
    setDraft('')
    const sent = attached
    setAttached(null)
    staged.clear()
    // Voice says the reply; a turn with an attachment goes to the tutor directly, in writing.
    if (live.voiceActive && !sent && files.length === 0) live.send(text)
    else void respond(text, sent, files)
  }

  // A picked question is attached, and the field gets focus once the picker has handed it back.
  const refocus = useRef(false)
  const pickQuestion = (question?: Question) => {
    setPicking(false)
    if (!question) return
    setAttached({ question, open: false, shown: false })
    refocus.current = true
  }
  useEffect(() => {
    if (!refocus.current) return
    refocus.current = false
    inputRef.current?.focus()
  })

  // "In this session": the concepts and this session's conversations (a lesson with a tutor).
  // A new conversation keeps how each concept stands (saved apart from the conversations).
  const startNew = () => {
    live.onEndVoice()
    setDraft('')
    onOpenConversation?.('new')
  }
  const rail =
    lessonId && tutored && onOpenConversation
      ? {
          syllabus: checklist,
          status,
          current,
          conversations: conversationsFor(progress, lessonId),
          open: convoId,
          onOpenConversation,
          onNewConversation: messages.some((m) => m.from === 'student') ? startNew : undefined,
        }
      : null

  return (
    <div className="study-session flex h-[100dvh] flex-col pt-3">
      <Breadcrumb mode="study" current={title}>
        {found && prep.length > 0 && (
          <button
            type="button"
            onClick={() =>
              navigate(
                drillUrl(
                  found.chapter,
                  found.lesson.id,
                  tierStart(prep, progress.drills).number,
                  `${PAGE_PATH.coaching}/${found.lesson.id}`,
                ),
              )
            }
            className={secondaryButton}
          >
            Drill {prep.length}{' '}
            <span className="max-[430px]:sr-only">
              {prep.length === 1 ? 'Question' : 'Questions'}
            </span>
          </button>
        )}
        {rail && <SessionSheetButton {...rail} />}
      </Breadcrumb>

      <div className="study-body flex min-h-0 flex-1">
        <div className="study-chat flex min-w-0 flex-1 flex-col">
          <div
            className="study-transcript min-h-0 flex-1 overflow-y-auto px-1 pt-8 pb-6"
            aria-live="polite"
          >
            <div className="study-thread space-y-6">
              {building && session.kind === 'custom' && (
                <BuildingSteps topic={session.session.topic} step={buildStep} />
              )}
              {!building && plan && <PlanCard plan={plan} onOpenLesson={onOpenLesson} />}
              {!building &&
                messages.map((m, i) =>
                  m.from === 'coach' ? (
                    <p
                      key={m.id}
                      data-at={i}
                      data-speaker="coach"
                      className={cn(
                        'wsp-conversation-message',
                        arrived(m.id),
                        i === highlight && 'rounded-lg bg-level-medium/15 px-3 py-2',
                      )}
                    >
                      {m.text}
                    </p>
                  ) : (
                    <div
                      key={m.id}
                      data-at={i}
                      className={cn(
                        'flex justify-end',
                        arrived(m.id),
                        i === highlight && 'rounded-lg bg-level-medium/15 px-3 py-2',
                      )}
                      data-speaker="student"
                    >
                      <p className="wsp-conversation-message" data-speaker="student">
                        {m.text}
                      </p>
                    </div>
                  ),
                )}
              {typing && <Typing label="Coach is typing" />}
            </div>
            <div ref={endRef} />
          </div>

          <div className="study-composer-dock shrink-0">
            <AIComposer
              inputRef={inputRef}
              label="Your response"
              // The hint sits in the field: a tutor will give the full answer when asked, which
              // students wouldn't otherwise guess.
              placeholder={
                attached
                  ? 'Ask about this question'
                  : tutored
                    ? 'Answer, or ask for the full answer'
                    : 'Answer in your own words'
              }
              value={shown}
              onChange={(value) => {
                if (speech.listening) speech.stop()
                setDraft(value)
                setNotice('')
              }}
              onSend={send}
              busy={typing || building}
              dictating={speech.listening}
              onDictate={() => {
                if (speech.listening) {
                  speech.stop()
                  setDraft(speech.transcript)
                } else speech.start(draft)
              }}
              error={notice || live.status || speech.error}
              voiceActive={live.voiceActive}
              voiceMicOff={live.voiceMicOff}
              voiceReady={live.voiceReady}
              onMuteVoice={live.onMuteVoice}
              onEndVoice={live.onEndVoice}
              onVoice={() => {
                speech.stop()
                live.start(lastCoach())
              }}
              // Only a tutor can take an attached question or files.
              actions={
                tutored && lesson ? [staged.action, attachQuestion(() => setPicking(true))] : []
              }
              attachment={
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
                            inputRef.current?.focus()
                          }}
                        />
                      </Suspense>
                    )}
                    {staged.chips}
                  </>
                )
              }
              mode={<ModeLabel mode="study" />}
            />
            {staged.input}
            {picking && lessonId && (
              <Suspense fallback={null}>
                <QuestionPicker lessonId={lessonId} onClose={pickQuestion} />
              </Suspense>
            )}
          </div>
        </div>
        {rail && <SessionRail {...rail} />}
      </div>
    </div>
  )
}

function BuildingSteps({ topic, step }: { topic: string; step: number }) {
  return (
    <div className="rounded-xl border border-card-border bg-surface p-4" role="status">
      <p className="text-[13px] text-card-body">
        Building your session on{' '}
        <span className="font-medium text-ink-strong">&ldquo;{topic}&rdquo;</span>
      </p>
      <ul className="mt-3 space-y-2">
        {BUILD_STEPS.map((label, i) => (
          <li
            key={label}
            className={cn(
              'flex items-center gap-2 text-[13px] transition-colors',
              i <= step ? 'text-ink-strong' : 'text-muted-faint',
            )}
          >
            {i < step ? (
              <Check className="size-4 text-ink-strong" strokeWidth={2.25} />
            ) : i === step ? (
              <LoaderCircle className="size-4 animate-spin text-icon-muted" strokeWidth={2} />
            ) : (
              <span className="size-4" />
            )}
            {label}
          </li>
        ))}
      </ul>
    </div>
  )
}

function PlanCard({
  plan,
  onOpenLesson,
}: {
  plan: SessionPlan
  onOpenLesson: (lessonId: string) => void
}) {
  return (
    <section
      aria-label="Session plan"
      className="rounded-xl border border-card-border bg-surface p-4"
    >
      <p className="text-[11.5px] font-medium tracking-wide text-muted uppercase">
        Your session plan
      </p>
      <h2 className="mt-1 text-[15px] leading-snug font-semibold text-ink-strong">{plan.title}</h2>
      <p className="mt-3 text-[12.5px] font-medium text-ink-strong">What we&apos;ll cover</p>
      <ol className="mt-1.5 space-y-1.5">
        {plan.steps.map((step, i) => (
          <li key={step} className="flex items-start gap-2.5 text-[13px] text-card-body">
            <span className="mt-px flex size-[18px] shrink-0 items-center justify-center rounded-full bg-tab text-[10.5px] font-semibold text-ink-strong">
              {i + 1}
            </span>
            {step}
          </li>
        ))}
      </ol>
      {plan.related.length > 0 && (
        <>
          <p className="mt-4 text-[12.5px] font-medium text-ink-strong">
            Related in the curriculum
          </p>
          <ul className="mt-1.5 space-y-1">
            {plan.related.map((r) => (
              <li key={r.lessonId}>
                <button
                  type="button"
                  onClick={() => onOpenLesson(r.lessonId)}
                  className="group flex items-center gap-1.5 text-[13px] text-ink-strong hover:underline"
                >
                  {r.title}
                  <span className="text-card-body">· {r.section}</span>
                  <ArrowRight
                    className="size-3.5 text-icon-muted group-hover:text-ink-strong"
                    strokeWidth={2}
                  />
                </button>
              </li>
            ))}
          </ul>
        </>
      )}
    </section>
  )
}
