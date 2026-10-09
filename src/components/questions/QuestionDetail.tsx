import {
  ArrowRight,
  AudioLines,
  ChevronLeft,
  ChevronRight,
  Eye,
  EyeOff,
  Keyboard,
  ListOrdered,
  MessageCircleQuestion,
  SlidersHorizontal,
  Search,
  Star,
  TriangleAlert,
  X,
} from 'lucide-react'
import {
  useCallback,
  useEffect,
  useId,
  useLayoutEffect,
  useRef,
  useState,
  type ReactNode,
  type RefObject,
} from 'react'
import { CHAPTERS, type Chapter } from '@/data/curriculum'
import { lastScore, scoreBandOf, toggleStar, toggleTag, useProgress } from '@/data/progress'
import { TAGS } from '@/data/questionMeta'
import { numberOf, type Question } from '@/data/questions'
import { tierOf } from '@/data/relevance'
import { findLesson } from '@/data/sessions'
import { openCoach } from '@/lib/coachBridge'
import { loadDrillMode, type DrillMode } from '@/lib/drillMode'
import { useRole } from '@/lib/role'
import { speechSupported, voiceSupported } from '@/lib/speech'
import { DrillPanel } from './DrillPanel'
import { MetaPipe, ScoreDot, TAG_UI, Tooltip, Wordings, WordingsToggle } from './MetaIcons'
import { exit, play, popStar } from '@/lib/motion'
import { cn, normalize } from '@/lib/utils'
import { QuestionMeta } from './MetaIcons'
import { AnswerText } from './AnswerText'
import { Modal } from '@/components/shared/Modal'

// One question on its own page, as a study card. `list` is the filtered list the student opened it
// from, so Previous, Next, and Contents walk that same list. The answer stays hidden until they ask
// for it, so the card works for self-testing, unless they switch on "Always show answers" to read
// instead. Practicing with the Coach is their call: it opens beside the card, never on its own.
// What the student is stepping through: a topic and any filters on it.
export type Browsing = {
  scope: string
  // `remove` drops that one filter; `controls` are the list's filter buttons, for the Filters panel.
  // Without them (as in Contents) the line only reports.
  filters: { key: string; label: string; icon?: ReactNode; remove?: () => void }[]
  controls?: ReactNode
}

// "Covered in study session: …" under the answer. Hidden for now; the drill result still offers
// the session ("Study the concepts").
const SHOW_SESSIONS = false

export function QuestionDetail({
  autoDrill = false,
  list,
  index,
  browsing,
  topic,
  listFor,
  onSwitch,
  onShowAll,
  chapterOf,
  onGo,
  onBack,
  onTopic,
  onOpenLesson,
}: {
  // Open with the Coach's drill already started (a ?drill=1 link from Progress or a study plan).
  autoDrill?: boolean
  list: Question[]
  index: number
  browsing: Browsing
  // The topic being browsed, the same filters applied to any topic, and a way to open a question
  // from another topic (which then becomes the list being browsed).
  topic: Chapter
  listFor: (topic: Chapter) => Question[]
  onSwitch: (topic: Chapter, question: Question) => void
  // Drops the filters but stays on this question; absent when nothing is filtered.
  onShowAll?: () => void
  chapterOf: (q: Question) => Chapter
  onGo: (index: number) => void
  onBack: () => void
  // All questions in the open question's topic, from the breadcrumb.
  onTopic: () => void
  onOpenLesson: (lessonId: string, from?: string) => void
}) {
  const progress = useProgress()
  const role = useRole()
  const x = list[index]
  const starred = !!progress.starred[x.id]
  // Every study session that covers this question, the main one first.
  const sessions = [...new Set([x.lesson, ...(x.lessons ?? [])])].flatMap((id) => {
    const found = findLesson(id)?.lesson
    return found ? [found] : []
  })
  // The part of the topic it belongs to, beside the topic over the question.
  const section = findLesson(x.lesson)?.section.title
  // The Coach's drill, in a panel beside the card (a sheet on smaller screens). It opens only when
  // asked, and stays open from question to question.
  const [drillMode, setDrillMode] = useState<DrillMode | null>(() => (autoDrill ? 'chat' : null))
  const drilling = drillMode !== null
  // Answers start hidden for self-testing, or shown with "Always show answers" (remembered), but
  // not while the Coach is asking for one. Show or Hide sets the current question only; the next
  // question starts from the preference. The preference is for questions to come: switching it
  // never changes the question on screen.
  const [alwaysShow, setAlwaysShow] = useState(loadAlwaysShow)
  const [shown, setShown] = useState<{ id: string; show: boolean } | null>(null)
  const revealed = shown?.id === x.id ? shown.show : alwaysShow && !drilling
  const answerId = useId()
  const answerRef = useRef<HTMLDivElement>(null)
  const answerToggleRef = useRef<HTMLButtonElement>(null)
  const setRevealed = useCallback(
    (show: boolean) => {
      if (!show && answerRef.current?.contains(document.activeElement))
        answerToggleRef.current?.focus()
      setShown({ id: x.id, show })
    },
    [x.id],
  )
  // Focus lands on the question when the page opens (not on the page body), and goes back to what
  // opened the Coach, or to the answer the Coach revealed, when it closes.
  const titleRef = useRef<HTMLHeadingElement>(null)
  const titleId = useId()
  const practiceRef = useRef<HTMLButtonElement>(null)
  const voiceRef = useRef<HTMLButtonElement>(null)
  const panelRef = useRef<HTMLDialogElement>(null)
  const panelId = useId()
  const opener = useRef<RefObject<HTMLElement | null>>(practiceRef)
  const focusAfterDrill = useRef<RefObject<HTMLElement | null> | null>(null)
  useEffect(() => titleRef.current?.focus({ preventScroll: true }), [])
  useEffect(() => {
    if (drilling) return
    focusAfterDrill.current?.current?.focus()
    focusAfterDrill.current = null
  }, [drilling])
  // Opens the Coach answering one way. The answer hides while it asks; with the Coach already
  // open, its buttons take focus into it instead.
  const practice = (mode: DrillMode, from: RefObject<HTMLElement | null>) => {
    if (drilling) return panelRef.current?.querySelector('textarea')?.focus()
    opener.current = from
    setShown(null)
    setDrillMode(mode)
  }
  // The panel plays its exit, then goes; focus moves on once it has.
  const endDrill = (focus: RefObject<HTMLElement | null>) => {
    focusAfterDrill.current = focus
    exit(panelRef.current, () => setDrillMode(null))
  }
  const lastDrill = progress.drills[x.id]
  // Drills saved before scores were kept count as not scored yet
  const score = lastScore(lastDrill)
  const tag = progress.tags[x.id]
  const [contentsOpen, setContentsOpen] = useState(false)
  // The variants list, open for one question at a time (closes when you move on).
  const [waysOpenFor, setWaysOpenFor] = useState<string | null>(null)
  const waysOpen = waysOpenFor === x.id
  const wordingsId = useId()
  const hasPrev = index > 0
  const hasNext = index < list.length - 1

  // Moving to another question: its answer and wordings start open or closed at once (rather than
  // collapsing around the new text), and the card's text fades in.
  const cardRef = useRef<HTMLElement>(null)
  const shownId = useRef(x.id)
  useLayoutEffect(() => {
    if (shownId.current === x.id) return
    shownId.current = x.id
    for (const el of document.querySelectorAll<HTMLElement>('.question-detail .answer-reveal')) {
      el.style.transition = 'none'
      void el.offsetHeight
      el.style.transition = ''
    }
    play(cardRef.current, [{ opacity: 0 }, { opacity: 1 }])
  }, [x.id])

  // Arrow keys step through the list; Space or Enter (off any control) shows or hides the answer.
  // Ignored while typing and inside the Coach's panel.
  useEffect(() => {
    if (contentsOpen) return
    const onKeyDown = (e: KeyboardEvent) => {
      const el = e.target as HTMLElement
      if (el.closest('input, textarea, select, [contenteditable], dialog')) return
      if (e.key === 'ArrowLeft' && hasPrev) onGo(index - 1)
      else if (e.key === 'ArrowRight' && hasNext) onGo(index + 1)
      else if ((e.key === ' ' || e.key === 'Enter') && !el.closest('button, a, summary')) {
        e.preventDefault()
        setRevealed(!revealed)
      } else return
    }
    document.addEventListener('keydown', onKeyDown)
    return () => document.removeEventListener('keydown', onKeyDown)
  }, [contentsOpen, hasPrev, hasNext, index, onGo, revealed, setRevealed])

  const secondary =
    'flex h-9 items-center gap-2 rounded-lg border border-card-border-hover bg-surface px-3.5 text-[13px] font-medium text-ink-strong transition-colors hover:bg-row'

  const position = `${(index + 1).toLocaleString()} of ${list.length.toLocaleString()}`
  return (
    <div className="question-detail mx-auto" data-coach={drilling || undefined}>
      <div className="question-main mx-auto flex min-h-screen w-full max-w-[820px] min-w-0 flex-col pt-3">
        <div className="question-navigation flex h-[50px] items-center justify-between gap-4 pt-1">
          <nav
            aria-label="Breadcrumb"
            className="flex min-w-0 flex-1 items-center gap-3 overflow-hidden"
          >
            <button
              type="button"
              onClick={onBack}
              aria-label="Back to all questions"
              className="-ml-1 flex size-8 shrink-0 items-center justify-center rounded-md text-icon-muted hover:bg-row hover:text-ink-strong"
            >
              <ChevronLeft className="size-4" strokeWidth={2} />
            </button>
            <ol className="flex min-w-0 items-center gap-2.5 text-[12.5px] font-medium text-muted">
              <li className="shrink-0">
                <button
                  type="button"
                  onClick={onBack}
                  className="underline-offset-2 hover:text-ink-strong hover:underline"
                >
                  Question Bank
                </button>
              </li>
              <li aria-hidden="true" className="text-icon-faint">
                /
              </li>
              <li className="min-w-0 truncate">
                <button
                  type="button"
                  onClick={onTopic}
                  className="max-w-full truncate underline-offset-2 hover:text-ink-strong hover:underline"
                >
                  {chapterOf(x)}
                </button>
              </li>
              <li aria-hidden="true" className="text-icon-faint">
                /
              </li>
              <li className="shrink-0 text-ink-strong" aria-current="page">
                {numberOf(x)}
              </li>
            </ol>
          </nav>
          <div className="flex shrink-0 items-center gap-1">
            {/* Which list this is, and its filters, folded into one button */}
            <FiltersMenu
              browsing={browsing}
              position={position}
              onShowAll={onShowAll}
              className="mr-1"
            />
            <button
              type="button"
              onClick={() => setContentsOpen(true)}
              className="flex h-8 items-center gap-1.5 rounded-lg border border-control-border px-2.5 text-[12.5px] text-ink hover:bg-row hover:text-ink-strong"
            >
              <ListOrdered className="size-3.5" strokeWidth={2} />
              Contents
            </button>
          </div>
        </div>

        {/* The card reads top to bottom: what it is, the question, the answer, then practice.
            Showing the answer moves nothing above it. */}
        <article
          ref={cardRef}
          aria-labelledby={titleId}
          className="study-card mt-6 rounded-xl border border-card-border bg-surface"
        >
          <div className="study-card-top flex items-start gap-3">
            <div className="study-card-meta flex min-h-9 min-w-0 flex-1 flex-wrap items-center gap-x-3 gap-y-1.5">
              {/* How the latest drill scored, first: read-only, the Coach sets it */}
              <span className="flex items-center gap-1.5 text-[12.5px] text-muted tabular-nums">
                <ScoreDot band={scoreBandOf(lastDrill)} />
                {score !== undefined ? `Last score ${score}/10` : 'Not yet scored'}
              </span>
              <MetaPipe />
              <QuestionMeta question={x} tier={tierOf(role, x)} hideWays />
              {/* Collapsed by default so the answer stays near the top; the drill rotates
                  through these wordings either way */}
              {x.variants && x.variants.length > 0 && (
                <WordingsToggle
                  count={x.variants.length + 1}
                  open={waysOpen}
                  onToggle={() => setWaysOpenFor(waysOpen ? null : x.id)}
                  controls={wordingsId}
                />
              )}
            </div>
            {/* The student's own marks for the question: Mastered or Weak (one at most), then
                the star */}
            <div className="study-card-marks flex shrink-0 items-center gap-1.5">
              {TAGS.map(({ id, label }) => {
                const on = tag === id
                const { icon: Icon, color, tint, filled } = TAG_UI[id]
                const name = label.toLowerCase()
                return (
                  <Tooltip key={id} label={on ? `Unmark ${name}` : `Mark as ${name}`} side="bottom">
                    <button
                      type="button"
                      aria-pressed={on}
                      aria-label={`Mark as ${name}`}
                      onClick={() => toggleTag(x.id, id)}
                      className={cn(
                        'flex size-9 items-center justify-center rounded-lg border border-control-border transition-colors',
                        on ? cn(color, tint) : 'text-icon-muted hover:bg-row hover:text-ink-strong',
                      )}
                    >
                      <Icon
                        aria-hidden="true"
                        className={cn('size-4', on && filled && 'fill-current')}
                        strokeWidth={1.75}
                      />
                    </button>
                  </Tooltip>
                )
              })}
              <Tooltip label={starred ? 'Unstar' : 'Star'} side="bottom-end">
                <button
                  type="button"
                  aria-pressed={starred}
                  aria-label={starred ? 'Unstar question' : 'Star question'}
                  onClick={(e) => {
                    if (!starred) popStar(e.currentTarget)
                    toggleStar(x.id)
                  }}
                  className={cn(
                    'flex size-9 items-center justify-center rounded-lg border border-control-border transition-colors hover:bg-row',
                    starred ? 'text-star' : 'text-icon-muted hover:text-ink-strong',
                  )}
                >
                  <Star className="star-fill size-4" strokeWidth={1.75} />
                </button>
              </Tooltip>
            </div>
          </div>

          <p className="study-card-label mt-7">
            {chapterOf(x)}
            {section && ` · ${section}`}
          </p>
          <h1
            ref={titleRef}
            id={titleId}
            tabIndex={-1}
            className="question-title mt-2 font-semibold text-ink-strong"
          >
            {x.q}
          </h1>
          {x.variants && x.variants.length > 0 && (
            <Wordings id={wordingsId} variants={x.variants} open={waysOpen} />
          )}

          <div className="mt-7 border-t border-card-border pt-5">
            <div className="flex flex-wrap items-center gap-x-2 gap-y-1">
              <h2 className="study-card-label mr-auto">Ideal answer</h2>
              <button
                ref={answerToggleRef}
                type="button"
                aria-expanded={revealed}
                aria-controls={answerId}
                onClick={() => setRevealed(!revealed)}
                className={cn(
                  'flex h-9 items-center gap-2 rounded-lg px-3.5 text-[13px] font-medium transition-colors',
                  revealed ? 'text-ink hover:bg-row' : 'bg-ink-strong text-on-ink hover:bg-ink',
                )}
              >
                {revealed ? (
                  <EyeOff className="size-4" strokeWidth={2} />
                ) : (
                  <Eye className="size-4" strokeWidth={2} />
                )}
                {revealed ? 'Hide answer' : 'Show answer'}
              </button>
              {/* A reading preference beside it: answers hidden or open on the questions to come */}
              <AnswersSwitch
                on={alwaysShow}
                onChange={(on) => {
                  // A preference for the questions to come: this one stays as it is
                  setRevealed(revealed)
                  setAlwaysShow(on)
                  saveAlwaysShow(on)
                }}
              />
            </div>
            <div
              ref={answerRef}
              id={answerId}
              className="answer-reveal"
              data-open={revealed}
              aria-hidden={!revealed}
              inert={!revealed}
            >
              <div className="answer-reveal-body">
                <AnswerText
                  text={x.a}
                  className="max-w-[65ch] pt-3 text-[15.5px] leading-[1.65] text-ink"
                />
                {x.keyPoints && x.keyPoints.length > 0 && <KeyPoints points={x.keyPoints} />}
              </div>
            </div>
          </div>

          {/* Practice is opt-in: the Coach's drill opens beside the card, typed or out loud, or
              the question goes to the AI Coach for an open conversation about it. */}
          <div className="mt-7 flex flex-wrap items-center gap-2 border-t border-card-border pt-5">
            <button
              ref={practiceRef}
              type="button"
              aria-haspopup="dialog"
              aria-expanded={drilling}
              aria-controls={drilling ? panelId : undefined}
              onClick={() => practice('chat', practiceRef)}
              className={secondary}
            >
              <Keyboard className="size-4" strokeWidth={2} />
              Practice with Coach
            </button>
            {speechSupported && voiceSupported && (
              <button
                ref={voiceRef}
                type="button"
                aria-haspopup="dialog"
                aria-expanded={drilling}
                aria-controls={drilling ? panelId : undefined}
                onClick={() => practice('voice', voiceRef)}
                className={secondary}
              >
                <AudioLines className="size-4" strokeWidth={2} />
                Answer out loud
              </button>
            )}
            <button
              type="button"
              onClick={() => openCoach({ kind: 'question', id: x.number, answerShown: revealed })}
              className="flex h-9 items-center gap-2 rounded-lg px-2.5 text-[13px] text-muted transition-colors hover:bg-row hover:text-ink-strong"
            >
              <MessageCircleQuestion className="size-4" strokeWidth={2} />
              Discuss in AI Coach
            </button>
          </div>
        </article>

        {SHOW_SESSIONS && sessions.length > 0 && (
          <div className="mt-5 flex flex-wrap items-center gap-x-3 gap-y-1.5 text-[13px]">
            <span className="text-muted">
              Covered in study session{sessions.length > 1 ? 's' : ''}:
            </span>
            {sessions.map((l) => (
              <button
                key={l.id}
                type="button"
                onClick={() => onOpenLesson(l.id)}
                className="flex items-center gap-1.5 font-medium text-ink-strong hover:underline"
              >
                {l.title}
                <ArrowRight className="size-3.5" strokeWidth={2} />
              </button>
            ))}
          </div>
        )}

        {/* Previous and Next right under the card, with where this is in the list. It stays in
            reach at the bottom of the screen while a long answer scrolls (the thumb's bar on
            phones). Once the answer is showing, Next is the card's main action. */}
        <nav aria-label="Previous and next question" className="question-steps">
          <StepButton
            direction="prev"
            question={hasPrev ? list[index - 1] : undefined}
            onClick={() => onGo(index - 1)}
          />
          <div className="text-center">
            <p className="text-[13px] font-medium whitespace-nowrap text-ink-strong tabular-nums">
              {position}
            </p>
            <p className="key-hint mt-0.5 text-[11.5px] whitespace-nowrap text-muted">
              <kbd>←</kbd> <kbd>→</kbd> move · <kbd>Space</kbd> answer
            </p>
          </div>
          <StepButton
            direction="next"
            question={hasNext ? list[index + 1] : undefined}
            primary={revealed}
            onClick={() => onGo(index + 1)}
          />
        </nav>

        {contentsOpen && (
          <Contents
            list={list}
            index={index}
            browsing={browsing}
            topic={topic}
            listFor={listFor}
            onSwitch={(t, q) => {
              setContentsOpen(false)
              onSwitch(t, q)
            }}
            chapterOf={chapterOf}
            onPick={(i) => {
              setContentsOpen(false)
              onGo(i)
            }}
            onClose={() => setContentsOpen(false)}
          />
        )}
      </div>

      {drillMode && (
        <CoachPanel ref={panelRef} id={panelId} onClose={() => endDrill(opener.current)}>
          <DrillPanel
            key={x.id}
            question={x}
            startMode={drillMode}
            onClose={() => endDrill(opener.current)}
            onShowAnswer={() => {
              endDrill(answerToggleRef)
              setRevealed(true)
            }}
            // The next question's drill starts the way they were answering (e.g. still talking).
            onNext={
              hasNext
                ? () => {
                    setDrillMode(loadDrillMode())
                    onGo(index + 1)
                  }
                : undefined
            }
            // Another question picked in the panel: it opens here, the panel staying open. One
            // outside this list opens in its own topic, as from Contents.
            onSwitchQuestion={(q) => {
              const at = list.findIndex((y) => y.id === q.id)
              if (at >= 0) onGo(at)
              else onSwitch(chapterOf(q), q)
            }}
          />
        </CoachPanel>
      )}
    </div>
  )
}

// The Coach's panel. From 1024px it docks beside the card and isn't modal, so the card stays in
// reach; narrower, it's a modal sheet over the page. One dialog either way, so the drill inside
// carries on across a resize or a zoom over that line. Escape closes it (after the composer's
// menu, when that's open).
const WIDE = '(min-width: 1024px)'

function CoachPanel({
  ref,
  id,
  onClose,
  children,
}: {
  ref: RefObject<HTMLDialogElement | null>
  id: string
  onClose: () => void
  children: ReactNode
}) {
  const modal = useRef(true)
  useLayoutEffect(() => {
    const dialog = ref.current!
    const wide = window.matchMedia?.(WIDE)
    const place = () => {
      const focused = dialog.contains(document.activeElement)
        ? (document.activeElement as HTMLElement)
        : null
      dialog.close()
      modal.current = !wide?.matches
      if (modal.current) dialog.showModal()
      else dialog.show()
      focused?.focus({ preventScroll: true })
    }
    place()
    wide?.addEventListener('change', place)
    return () => {
      wide?.removeEventListener('change', place)
      dialog.close()
    }
  }, [ref])
  return (
    <dialog
      ref={ref}
      id={id}
      aria-label="Practice with Coach"
      className="coach-panel"
      onCancel={(e) => {
        e.preventDefault()
        onClose()
      }}
      onKeyDown={(e) => {
        if (e.key !== 'Escape') return
        // An open menu inside takes the Escape; the panel stays
        if ((e.target as Element).closest('details[open]')) return e.preventDefault()
        // A modal sheet closes through its cancel event
        if (!modal.current) onClose()
      }}
    >
      {children}
    </dialog>
  )
}

// Previous or Next under the card: a short label, with a one-line preview of that question where
// there's room. The whole question is its name and tooltip. At either end of the list it stays, off.
function StepButton({
  direction,
  question,
  primary = false,
  onClick,
}: {
  direction: 'prev' | 'next'
  question?: Question
  primary?: boolean
  onClick: () => void
}) {
  const next = direction === 'next'
  const label = next ? 'Next' : 'Previous'
  const Icon = next ? ChevronRight : ChevronLeft
  return (
    <button
      type="button"
      disabled={!question}
      onClick={onClick}
      title={question?.q}
      aria-label={question ? `${label} question: ${question.q}` : `${label} question`}
      className={cn(
        'question-step flex w-full min-w-0 items-center gap-2 rounded-lg border px-3 py-1.5 transition-colors disabled:pointer-events-none disabled:opacity-40',
        next ? 'flex-row-reverse text-right' : 'text-left',
        primary && question
          ? 'border-ink-strong bg-ink-strong text-on-ink hover:bg-ink'
          : 'border-card-border-hover bg-surface text-ink-strong hover:bg-row',
      )}
    >
      <Icon className="size-4 shrink-0" strokeWidth={2} />
      <span className="min-w-0">
        <span className="block text-[13.5px] font-medium">{label}</span>
        {question && (
          <span className="question-step-preview block truncate text-[12px] opacity-75">
            {question.q}
          </span>
        )}
      </span>
    </button>
  )
}

// Side panel listing every question in the current list, searchable, with the current one marked.
function Contents({
  list,
  index,
  browsing,
  topic,
  listFor,
  onSwitch,
  chapterOf,
  onPick,
  onClose,
}: {
  list: Question[]
  index: number
  browsing: Browsing
  topic: Chapter
  listFor: (topic: Chapter) => Question[]
  onSwitch: (topic: Chapter, question: Question) => void
  chapterOf: (q: Question) => Chapter
  onPick: (index: number) => void
  onClose: () => void
}) {
  const progress = useProgress()
  const [query, setQuery] = useState('')
  // Narrows only this panel; picking a question still steps through the full list after.
  const [starredOnly, setStarredOnly] = useState(false)
  const currentRef = useRef<HTMLButtonElement>(null)
  const q = normalize(query.trim())
  // Another topic can be looked at here without leaving this question until one is picked.
  const [shownTopic, setShownTopic] = useState(topic)
  const otherTopic = shownTopic !== topic
  const shownList = otherTopic ? listFor(shownTopic) : list
  const items = shownList
    .map((x, i) => ({ x, i }))
    .filter(({ x }) => !starredOnly || progress.starred[x.id])
    .filter(({ x }) => !q || normalize(`${numberOf(x)} ${x.q}`).includes(q))
  // A topic label before each run of questions from a new topic (when a list spans several).
  const multiTopic = new Set(shownList.map(chapterOf)).size > 1

  useEffect(() => {
    currentRef.current?.scrollIntoView({ block: 'center' })
  }, [])

  return (
    <Modal label="Contents" drawer onClose={onClose}>
      <div className="relative flex h-full w-[420px] max-w-full flex-col border-l border-card-border bg-surface shadow-lg">
        <div className="flex items-center justify-between px-5 pt-4 pb-3">
          <p className="text-[15px] font-semibold text-ink-strong">Contents</p>
          <button
            type="button"
            aria-label="Close contents"
            data-close
            className="flex size-7 items-center justify-center rounded-md text-icon-muted hover:bg-row hover:text-ink-strong"
          >
            <X className="size-4" strokeWidth={2} />
          </button>
        </div>
        <select
          aria-label="Topic"
          value={shownTopic}
          onChange={(e) => setShownTopic(e.target.value as Chapter)}
          className="mx-5 mb-2.5 h-9 rounded-lg border border-control-border bg-surface px-2.5 text-[13px] font-medium text-ink-strong"
        >
          {CHAPTERS.map((c) => (
            <option key={c} value={c}>
              {c}
            </option>
          ))}
        </select>
        <BrowsingLine
          browsing={{
            scope: shownTopic,
            filters: browsing.filters.map((f) => ({ key: f.key, label: f.label, icon: f.icon })),
          }}
          position={`${shownList.length.toLocaleString()} ${shownList.length === 1 ? 'question' : 'questions'}`}
          className="mx-5 mb-3"
        />
        <div className="mx-5 mb-2 flex items-center gap-2">
          <label className="flex min-h-9 min-w-0 flex-1 items-center gap-2 rounded-lg border border-control-border px-3">
            <Search className="size-3.5 shrink-0 text-search-icon" strokeWidth={2} />
            <input
              type="search"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder="Find a question or number"
              aria-label="Find a question"
              className="min-w-0 flex-1 self-stretch bg-transparent text-[13px] text-ink outline-none placeholder:text-search-placeholder"
            />
          </label>
          <button
            type="button"
            aria-pressed={starredOnly}
            onClick={() => setStarredOnly((v) => !v)}
            className={cn(
              'flex h-9 shrink-0 items-center gap-1.5 rounded-lg border border-control-border px-2.5 text-[12.5px] whitespace-nowrap transition-colors',
              starredOnly
                ? 'border-star bg-star/10 font-medium text-star'
                : 'text-ink hover:bg-row',
            )}
          >
            <Star className="star-fill size-3.5" strokeWidth={1.75} />
            Starred
          </button>
        </div>
        <ol className="min-h-0 flex-1 overflow-y-auto px-3 pb-4">
          {items.map(({ x, i }, n) => {
            const topic = chapterOf(x)
            const newTopic = multiTopic && !q && (n === 0 || chapterOf(items[n - 1].x) !== topic)
            return (
              <li key={x.id}>
                {newTopic && (
                  <p className="px-2 pt-4 pb-1 text-[11.5px] font-medium text-muted">{topic}</p>
                )}
                <button
                  ref={!otherTopic && i === index ? currentRef : undefined}
                  type="button"
                  aria-current={!otherTopic && i === index ? 'true' : undefined}
                  onClick={() => (otherTopic ? onSwitch(shownTopic, x) : onPick(i))}
                  className={cn(
                    'flex w-full gap-3 rounded-md px-2 py-2 text-left text-[13px] leading-snug transition-colors',
                    !otherTopic && i === index
                      ? 'bg-tab font-medium text-ink-strong'
                      : 'text-ink hover:bg-row hover:text-ink-strong',
                  )}
                >
                  <span className="w-[62px] shrink-0 text-[12px] font-medium whitespace-nowrap text-muted tabular-nums">
                    {numberOf(x)}
                  </span>
                  <span className="min-w-0 flex-1">{x.q}</span>
                  {progress.starred[x.id] && (
                    <Star
                      aria-label="Starred"
                      className="mt-0.5 size-3.5 shrink-0 fill-current text-star"
                      strokeWidth={1.75}
                    />
                  )}
                </button>
              </li>
            )
          })}
          {items.length === 0 && (
            <p className="px-2 pt-4 text-[13px] text-card-body">
              {starredOnly && !q
                ? 'No starred questions in this list yet.'
                : 'No question matches that.'}
            </p>
          )}
        </ol>
      </div>
    </Modal>
  )
}

// "Browsing: Accounting · Hard · Always asked — 12 of 45 · Show all in Accounting". Says which list
// Previous, Next, and Contents walk, since the filters themselves live on the list page.
function BrowsingLine({
  browsing,
  position,
  onShowAll,
  className,
}: {
  browsing: Browsing
  position: string
  onShowAll?: () => void
  className?: string
}) {
  return (
    <div
      role="group"
      aria-label="Browsing"
      className={cn(
        'flex flex-wrap items-center gap-x-2 gap-y-1.5 text-[12.5px] text-muted',
        className,
      )}
    >
      <span>Browsing:</span>
      <span className="font-medium text-ink-strong">{browsing.scope}</span>
      {browsing.filters.map((f) => (
        <span
          key={f.key}
          className={cn(
            'flex h-6 items-center gap-1.5 rounded-full bg-tab pl-2.5 text-[12px] text-ink',
            f.remove ? 'pr-1' : 'pr-2.5',
          )}
        >
          {f.icon}
          {f.label}
          {f.remove && (
            <button
              type="button"
              aria-label={`Remove ${f.label}`}
              onClick={f.remove}
              className="flex size-4 items-center justify-center rounded-full text-icon-muted hover:text-ink-strong"
            >
              <X className="size-3" strokeWidth={2.25} />
            </button>
          )}
        </span>
      ))}
      <span aria-hidden="true">—</span>
      <span className="tabular-nums">{position}</span>
      {onShowAll && (
        <>
          <span aria-hidden="true">·</span>
          <button
            type="button"
            onClick={onShowAll}
            className="text-ink-strong underline-offset-2 hover:underline"
          >
            Show all in {browsing.scope}
          </button>
        </>
      )}
    </div>
  )
}

// "Always show answers": a labeled switch, for the questions to come.
function AnswersSwitch({ on, onChange }: { on: boolean; onChange: (on: boolean) => void }) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={on}
      onClick={() => onChange(!on)}
      className="flex h-9 items-center gap-1.5 rounded-lg px-1.5 text-[12.5px] whitespace-nowrap text-muted transition-colors hover:bg-row hover:text-ink-strong"
    >
      Always show answers
      <span
        aria-hidden="true"
        className={cn(
          'relative h-4 w-7 shrink-0 rounded-full border transition-colors',
          on ? 'border-brand bg-brand' : 'border-control-border bg-tab',
        )}
      >
        <span
          className={cn(
            'absolute top-[2px] left-[2px] size-2.5 rounded-full transition-[translate,background-color] duration-(--motion-reveal)',
            on ? 'translate-x-[11px] bg-page' : 'bg-icon-muted',
          )}
        />
      </span>
    </button>
  )
}

const ALWAYS_SHOW_KEY = 'question-always-show-answers'

// A per-browser reading preference, so it's remembered across visits.
function loadAlwaysShow() {
  try {
    return localStorage.getItem(ALWAYS_SHOW_KEY) === '1'
  } catch {
    return false
  }
}

function saveAlwaysShow(on: boolean) {
  try {
    localStorage.setItem(ALWAYS_SHOW_KEY, on ? '1' : '0')
  } catch {
    // Storage can be blocked; the choice still applies for this visit.
  }
}

const WATCH_OUT = /^Watch out:\s*/i

// The must-say points, with a trailing "Watch out:" trap called out in amber.
function KeyPoints({ points }: { points: string[] }) {
  return (
    <section aria-label="Key points to remember" className="mt-6 max-w-[60ch]">
      <h2 className="study-card-label">Key points to remember</h2>
      <ul className="mt-2.5 space-y-2">
        {points.map((point) => {
          const warn = WATCH_OUT.test(point)
          return (
            <li key={point} className="flex gap-2.5 text-[14px] leading-snug text-ink">
              {warn ? (
                <TriangleAlert
                  aria-hidden="true"
                  className="mt-[2px] size-3.5 shrink-0 text-level-medium"
                  strokeWidth={2.25}
                />
              ) : (
                <span
                  aria-hidden="true"
                  className="mt-[7px] size-1.5 shrink-0 rounded-full bg-ink-strong"
                />
              )}
              <span>
                {warn && <span className="font-medium text-ink-strong">Watch out: </span>}
                {point.replace(WATCH_OUT, '')}
              </span>
            </li>
          )
        })}
      </ul>
    </section>
  )
}

// "Filters" sits beside Contents: it says how many filters are on, and opens the list it's
// browsing (topic, filters as removable chips, Show all) with the list's own filter buttons, so
// filters can change without going back to the list. Closes on a click outside or Escape.
function FiltersMenu({
  browsing,
  position,
  onShowAll,
  className,
}: {
  browsing: Browsing
  position: string
  onShowAll?: () => void
  className?: string
}) {
  const [open, setOpen] = useState(false)
  // The panel opens toward the wider side of the button, so it stays on screen when the bar wraps
  // and the button sits at the left edge (phones, zoom).
  const [alignLeft, setAlignLeft] = useState(false)
  const rootRef = useRef<HTMLDivElement>(null)
  const buttonRef = useRef<HTMLButtonElement>(null)
  const panelRef = useRef<HTMLDivElement>(null)
  // It fades out before it unmounts.
  const close = () => exit(panelRef.current, () => setOpen(false))
  useEffect(() => {
    if (!open) return
    const onPointerDown = (e: PointerEvent) => {
      if (!rootRef.current?.contains(e.target as Node)) close()
    }
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        close()
        buttonRef.current?.focus()
      }
    }
    document.addEventListener('pointerdown', onPointerDown)
    document.addEventListener('keydown', onKeyDown)
    return () => {
      document.removeEventListener('pointerdown', onPointerDown)
      document.removeEventListener('keydown', onKeyDown)
    }
  }, [open])
  const on = browsing.filters.length

  return (
    <div ref={rootRef} className={cn('relative', className)}>
      <button
        ref={buttonRef}
        type="button"
        aria-expanded={open}
        aria-label={on ? `Filters (${on} on)` : 'Filters'}
        onClick={(e) => {
          const r = e.currentTarget.getBoundingClientRect()
          setAlignLeft(r.left + r.width / 2 < window.innerWidth / 2)
          if (open) close()
          else setOpen(true)
        }}
        className={cn(
          'flex h-8 items-center gap-1.5 rounded-lg border px-2.5 text-[12.5px] transition-colors',
          open
            ? 'border-ink-strong bg-ink-strong text-on-ink'
            : 'border-control-border text-ink hover:bg-row hover:text-ink-strong',
        )}
      >
        <SlidersHorizontal className="size-3.5" strokeWidth={2} />
        Filters
        {on > 0 && (
          <span
            aria-hidden="true"
            className={cn(
              'enter-pop flex h-4 min-w-4 items-center justify-center rounded-full px-1 text-[10.5px] font-semibold tabular-nums',
              open ? 'bg-on-ink text-ink-strong' : 'bg-ink-strong text-on-ink',
            )}
          >
            {on}
          </span>
        )}
      </button>
      {open && (
        <div
          ref={panelRef}
          role="dialog"
          aria-label="Filters"
          className={cn(
            'wsp-popover absolute top-full z-30 mt-2 flex w-max max-w-[min(640px,calc(100vw-1.5rem))] flex-col items-start gap-3 rounded-xl border border-card-border bg-surface p-4 shadow-lg',
            alignLeft ? 'left-0' : 'right-0',
          )}
        >
          <BrowsingLine browsing={browsing} position={position} onShowAll={onShowAll} />
          {browsing.controls && (
            <div className="flex flex-col items-start gap-2 border-t border-card-border pt-3">
              {browsing.controls}
            </div>
          )}
        </div>
      )}
    </div>
  )
}
