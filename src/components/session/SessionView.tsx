import { ArrowRight, ArrowUp, Check, ChevronLeft, LoaderCircle, RotateCcw } from 'lucide-react'
import { useEffect, useEffectEvent, useRef, useState } from 'react'
import {
  conversationById,
  conversationToResume,
  newConversation,
  recordSessionConcept,
  saveConversation,
  useProgress,
} from '@/data/progress'
import { currentUrl, historyState, navigate } from '@/lib/router'
import { conceptItem, syllabusFor } from '@/data/syllabus'
import {
  coachReply,
  findLesson,
  message,
  openSession,
  type Message,
  type SessionPlan,
  type SessionRef,
} from '@/data/sessions'
import { aiSession } from '@/lib/sessionAI'
import { cn } from '@/lib/utils'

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
// coming from the Report Card or a drill always starts a new one. Start over begins a new one;
// earlier ones are found through Search history.
//
// The tutor opens by saying what the session covers and what the student's drills show about its
// concepts (none drilled yet, which need work, or all solid, plus what a drill it came from
// missed), then asks where to start rather than diving in.
export function SessionView({
  session,
  focus,
  from,
  conversation,
  at,
  onOpenConversation,
  onBack,
  onOpenLesson,
}: {
  session: SessionRef
  focus?: string
  from?: string
  conversation?: string
  // A message to open at (from search): scrolled to and highlighted until the student replies.
  at?: number
  onOpenConversation?: (id: string) => void
  onBack: () => void
  onOpenLesson: (lessonId: string) => void
}) {
  const [{ crumb, title, plan, messages: opening }] = useState(() => openSession(session))
  const lessonId = session.kind === 'lesson' ? session.lessonId : null
  const lesson = lessonId ? findLesson(lessonId)?.lesson : undefined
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
  const [{ id: convoId, startedAt }] = useState(() => resumed ?? newConversation())
  // Saved once the student says something (just opening a session isn't a conversation yet).
  const started = useRef(!!resumed)
  const [covered, setCovered] = useState<string[]>(resumed?.covered ?? [])
  const [current, setCurrent] = useState<string | null>(resumed?.current ?? null)
  const initial = focusTitle
    ? [
        message(
          'coach',
          `Let's start with ${focusTitle.charAt(0).toLowerCase()}${focusTitle.slice(1)}, since that's what's been tripping you up. Once you've got it, we can keep going with the rest of this session, or you can test yourself on it from the Report Card.`,
        ),
        ...opening,
      ]
    : opening
  // A just-built custom session plays a short "building" step before the plan and first question.
  const [buildStep, setBuildStep] = useState(
    session.kind === 'custom' && session.fresh ? 0 : BUILD_STEPS.length,
  )
  const building = buildStep < BUILD_STEPS.length
  const [messages, setMessages] = useState<Message[]>(() =>
    resumed ? resumed.messages.map((m) => message(m.from, m.text)) : initial,
  )
  const [draft, setDraft] = useState('')
  const [typing, setTyping] = useState(false)
  const turn = useRef(0)
  const endRef = useRef<HTMLDivElement>(null)
  const inputRef = useRef<HTMLTextAreaElement>(null)
  const canSend = draft.trim().length > 0 && !typing && !building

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
      import('@/data/questions'),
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
              score: outOf10(last.points, last.helped),
              takeaway: last.takeaway ?? '',
            }
          : null,
    }
  }

  // One tutor turn: the reply, the concept it's on now, and any quick checks just finished. Null
  // when AI isn't available.
  const tutor = async (history: Message[], text: string) => {
    if (!tutored || !lesson) return null
    record.current ??= await drillRecord()
    const reply = await aiSession({
      lesson: { title: lesson.title, intro: lesson.intro },
      syllabus,
      status,
      current,
      focus: focusItem,
      record: record.current.concepts,
      fromDrill: record.current.fromDrill,
      history: history.map((m) => ({ from: m.from, text: m.text })),
      text,
    })
    if (!reply) return null
    setCurrent(reply.current)
    for (const u of reply.updates) recordSessionConcept(lessonId!, u.concept, u.status)
    const marked = reply.updates.map((u) => u.concept)
    if (marked.length) setCovered((c) => [...c, ...marked.filter((id) => !c.includes(id))])
    return reply.reply
  }

  // Save the conversation as it goes. The first save puts its id in the URL (keeping the rest),
  // so a reload reopens this conversation.
  useEffect(() => {
    if (!lessonId || !started.current) return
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
      messages: messages.map((m) => ({ from: m.from, text: m.text })),
      current,
      covered,
    })
    if (first) {
      const url = currentUrl()
      url.searchParams.set('c', convoId)
      navigate(url.pathname + url.search, { replace: true, state: historyState() })
    }
  }, [messages, current, covered, lessonId, focus, from, convoId, startedAt])

  // With a tutor, the session opens on its first concept (or the focus) instead of the scripted
  // opener, which stays as the fallback.
  // A resumed conversation just carries on.
  const begin = useEffectEvent(async () => {
    if (!tutored || resumed) return
    setTyping(true)
    const reply = await tutor([], '')
    if (reply) setMessages([message('coach', reply)])
    setTyping(false)
  })
  useEffect(() => {
    const t = setTimeout(begin, 0)
    return () => clearTimeout(t)
  }, [])

  const send = async () => {
    if (!canSend) return
    const text = draft.trim()
    const history = messages
    started.current = true
    setHighlight(undefined)
    setMessages((m) => [...m, message('student', text)])
    setDraft('')
    setTyping(true)
    const reply = (await tutor(history, text)) ?? coachReply(turn.current++)
    setMessages((m) => [...m, message('coach', reply)])
    setTyping(false)
  }

  return (
    <div className="mx-auto flex h-[100dvh] max-w-[1024px] flex-col">
      <nav aria-label="Breadcrumb" className="flex h-[50px] shrink-0 items-center gap-3 pt-1">
        <button
          type="button"
          onClick={onBack}
          aria-label="Back to all sessions"
          className="-ml-1 flex size-7 items-center justify-center rounded-md text-crumb hover:bg-row hover:text-ink-strong"
        >
          <ChevronLeft className="size-[18px]" strokeWidth={2} />
        </button>
        <ol className="flex min-w-0 items-center gap-2.5 text-[14.5px] font-medium text-ink-strong">
          <li className="shrink-0">
            <button type="button" onClick={onBack} className="hover:underline">
              {crumb}
            </button>
          </li>
          <li aria-hidden="true" className="text-crumb">
            /
          </li>
          <li className="truncate" aria-current="page">
            {title}
          </li>
        </ol>
        {/* A fresh conversation, once this one has started. Earlier ones stay saved and are found
            through Search history. */}
        {lessonId &&
          tutored &&
          onOpenConversation &&
          messages.some((m) => m.from === 'student') && (
            <button
              type="button"
              onClick={() => onOpenConversation('new')}
              className="ml-auto flex h-8 shrink-0 items-center gap-1.5 rounded-lg px-2.5 text-[12.5px] text-muted hover:bg-row hover:text-ink-strong"
            >
              <RotateCcw className="size-3.5" strokeWidth={2} />
              Start over
            </button>
          )}
      </nav>

      <div className="min-h-0 flex-1 overflow-y-auto px-6 pt-8 pb-6" aria-live="polite">
        <div className="space-y-7">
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
                  className={cn(
                    'text-[15px] leading-[1.55] text-ink-strong',
                    i === highlight && '-mx-3 rounded-lg bg-level-medium/15 px-3 py-2',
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
                    i === highlight && '-mx-3 rounded-lg bg-level-medium/15 px-3 py-2',
                  )}
                >
                  <p className="max-w-[75%] rounded-lg bg-student px-4 py-2 text-[15px] leading-[1.4] text-student-ink">
                    {m.text}
                  </p>
                </div>
              ),
            )}
          {typing && (
            <p className="flex gap-1 py-2" aria-label="Coach is typing">
              {[0, 150, 300].map((delay) => (
                <span
                  key={delay}
                  className="size-1.5 animate-bounce rounded-full bg-crumb"
                  style={{ animationDelay: `${delay}ms` }}
                />
              ))}
            </p>
          )}
        </div>
        <div ref={endRef} />
      </div>

      <form
        onSubmit={(e) => {
          e.preventDefault()
          send()
        }}
        className="ai-composer mb-3 flex min-h-[65px] shrink-0 gap-3 py-3 pr-3 pl-4"
      >
        <textarea
          ref={inputRef}
          value={draft}
          onChange={(e) => setDraft(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === 'Enter' && !e.shiftKey) {
              e.preventDefault()
              send()
            }
          }}
          aria-label="Your response"
          placeholder="Type your response… (Enter to send, Shift+Enter for new line)"
          rows={1}
          className="[field-sizing:content] max-h-40 min-w-0 flex-1 resize-none bg-transparent py-2 text-ink placeholder:text-placeholder"
        />
        <button
          type="submit"
          aria-label="Send"
          disabled={!canSend}
          className={cn(
            'flex size-9 shrink-0 items-center justify-center self-start rounded-md transition-colors',
            canSend ? 'bg-brand text-page hover:brightness-95' : 'bg-send text-ink-strong',
          )}
        >
          <ArrowUp className="size-[18px]" strokeWidth={2} />
        </button>
      </form>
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
              <LoaderCircle className="size-4 animate-spin text-crumb" strokeWidth={2} />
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
                    className="size-3.5 text-crumb group-hover:text-ink-strong"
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
