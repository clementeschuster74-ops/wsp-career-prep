import {
  ArrowRight,
  Plus,
  Minus,
  ChevronLeft,
  ChevronRight,
  Eye,
  EyeOff,
  ListOrdered,
  MessagesSquare,
  SlidersHorizontal,
  AudioLines,
  Keyboard,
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
  type Ref,
  type RefObject,
} from 'react'
import { CHAPTERS, type Chapter } from '@/data/curriculum'
import { scoreLabel, toggleStar, useProgress } from '@/data/progress'
import { numberOf, type Question } from '@/data/questions'
import { findLesson } from '@/data/sessions'
import { loadDrillMode, type DrillMode } from '@/lib/drillMode'
import { DrillPanel } from './DrillPanel'
import { MetaPipe, Tooltip } from './MetaIcons'
import { exit, play, popStar } from '@/lib/motion'
import { cn, normalize } from '@/lib/utils'
import { QuestionMeta } from './MetaIcons'
import { AnswerText } from './AnswerText'
import { Modal } from '@/components/shared/Modal'

// One question on its own page. `list` is the filtered list the student opened it from, so Previous,
// Next, and Contents walk that same list. The answer stays hidden until they ask for it, so the page
// works for self-testing, unless they switch on "Always show answers" to read instead.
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
  // Open with the drill already started (from the Report Card).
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
  const x = list[index]
  const starred = !!progress.starred[x.id]
  // Every study session that covers this question, the main one first.
  const sessions = [...new Set([x.lesson, ...(x.lessons ?? [])])].flatMap((id) => {
    const found = findLesson(id)?.lesson
    return found ? [found] : []
  })
  // Answers start hidden for self-testing, or shown with "Always show answers" (remembered). Show
  // or Hide sets the current question only; the next question starts from the preference. The
  // preference is for questions to come: switching it never changes the question on screen.
  const [alwaysShow, setAlwaysShow] = useState(loadAlwaysShow)
  const [shown, setShown] = useState<{ id: string; show: boolean } | null>(null)
  const revealed = shown?.id === x.id ? shown.show : alwaysShow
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
  // A drill runs in place of the answer, under the question, and stays open from question to
  // question.
  const [drillMode, setDrillMode] = useState<DrillMode | null>(() => (autoDrill ? 'chat' : null))
  const drilling = drillMode !== null
  // Once a drill has run, the answer card rises back in when it ends (not on the page's first load).
  const [drilled, setDrilled] = useState(drilling)
  if (drilling && !drilled) setDrilled(true)
  // Focus lands on the question when the page opens (not on the page body), and on the Drill
  // button, or the answer the drill revealed, when a drill closes.
  const titleRef = useRef<HTMLHeadingElement>(null)
  const drillRef = useRef<HTMLButtonElement>(null)
  const focusAfterDrill = useRef<RefObject<HTMLElement | null> | null>(null)
  useEffect(() => titleRef.current?.focus({ preventScroll: true }), [])
  useEffect(() => {
    if (drilling) return
    focusAfterDrill.current?.current?.focus()
    focusAfterDrill.current = null
  }, [drilling])
  const lastDrill = progress.drills[x.id]
  const lastScore = lastDrill && scoreLabel(lastDrill)
  // Drills saved before scores were kept count as not scored yet
  const scored = lastScore !== 'Not scored' ? lastScore : undefined
  const [contentsOpen, setContentsOpen] = useState(false)
  // The variants list, open for one question at a time (closes when you move on).
  const [waysOpenFor, setWaysOpenFor] = useState<string | null>(null)
  const waysOpen = waysOpenFor === x.id
  const hasPrev = index > 0
  const hasNext = index < list.length - 1

  // Moving to another question: its answer and wordings start open or closed at once (rather than
  // collapsing around the new text), and its title and answer fade in.
  const headRef = useRef<HTMLDivElement>(null)
  const workRef = useRef<HTMLDivElement>(null)
  const shownId = useRef(x.id)
  useLayoutEffect(() => {
    if (shownId.current === x.id) return
    shownId.current = x.id
    for (const el of document.querySelectorAll<HTMLElement>('.question-detail .answer-reveal')) {
      el.style.transition = 'none'
      void el.offsetHeight
      el.style.transition = ''
    }
    play(headRef.current, [{ opacity: 0 }, { opacity: 1 }])
    if (!drilling) play(workRef.current, [{ opacity: 0 }, { opacity: 1 }])
  }, [x.id, drilling])

  // Arrow keys step through the list; Space shows or hides the answer. Ignored while typing.
  useEffect(() => {
    if (contentsOpen || drilling) return
    const onKeyDown = (e: KeyboardEvent) => {
      const el = e.target as HTMLElement
      if (el.closest('input, textarea, select, [contenteditable]')) return
      if (e.key === 'ArrowLeft' && hasPrev) onGo(index - 1)
      else if (e.key === 'ArrowRight' && hasNext) onGo(index + 1)
      else if (e.key === ' ' && !el.closest('button')) {
        e.preventDefault()
        setRevealed(!revealed)
      } else return
    }
    document.addEventListener('keydown', onKeyDown)
    return () => document.removeEventListener('keydown', onKeyDown)
  }, [
    contentsOpen,
    drilling,
    hasPrev,
    hasNext,
    index,
    onGo,
    x.id,
    alwaysShow,
    revealed,
    setRevealed,
  ])

  const step =
    'flex size-8 items-center justify-center rounded-md text-ink transition-colors hover:bg-row disabled:pointer-events-none disabled:text-icon-faint'

  const position = `${(index + 1).toLocaleString()} of ${list.length.toLocaleString()}`
  const page = (
    <div className="question-detail mx-auto flex min-h-screen max-w-[820px] flex-col pt-3">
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
            className="mr-1 flex h-8 items-center gap-1.5 rounded-lg border border-control-border px-2.5 text-[12.5px] text-ink hover:bg-row hover:text-ink-strong"
          >
            <ListOrdered className="size-3.5" strokeWidth={2} />
            Contents
          </button>
          {/* Kept together when the bar wraps on phones */}
          <div className="ml-auto flex">
            <button
              type="button"
              aria-label="Previous question"
              title="Previous (←)"
              disabled={!hasPrev}
              onClick={() => onGo(index - 1)}
              className={step}
            >
              <ChevronLeft className="size-4" strokeWidth={2} />
            </button>
            <button
              type="button"
              aria-label="Next question"
              title="Next (→)"
              disabled={!hasNext}
              onClick={() => onGo(index + 1)}
              className={step}
            >
              <ChevronRight className="size-4" strokeWidth={2} />
            </button>
          </div>
        </div>
      </div>

      <div ref={headRef} className="mt-6 flex items-start gap-4">
        <div className="min-w-0 flex-1">
          <h1
            ref={titleRef}
            tabIndex={-1}
            className="question-title text-[24px] leading-[1.3] font-semibold tracking-[-0.02em] text-ink-strong max-[700px]:text-[21px]"
          >
            {x.q}
          </h1>
          <div className="mt-2.5 flex flex-wrap items-center gap-x-3 gap-y-1">
            {/* How the latest drill scored, first */}
            <span className="text-[12px] text-muted">
              {scored ? (
                <>
                  Last score: <span className="font-medium text-ink">{scored}</span>
                </>
              ) : (
                'Not yet scored'
              )}
            </span>
            <MetaPipe />
            <QuestionMeta question={x} hideWays />
            {/* Collapsed by default so the drill stays near the top; the drill rotates through
                these wordings either way */}
            {x.variants && x.variants.length > 0 && <MetaPipe />}
            {x.variants && x.variants.length > 0 && (
              <button
                type="button"
                aria-expanded={waysOpen}
                onClick={() => setWaysOpenFor(waysOpen ? null : x.id)}
                className="flex items-center gap-1 text-[12px] text-muted hover:text-ink-strong"
              >
                <MessagesSquare className="size-3.5 text-icon-muted" strokeWidth={2} />
                {x.variants.length + 1} wordings
                {/* + turns to − by fading its upright */}
                <span aria-hidden="true" className="grid *:col-start-1 *:row-start-1">
                  <Minus className="size-3.5" strokeWidth={2} />
                  <Plus
                    className={cn('size-3.5 transition-opacity', waysOpen && 'opacity-0')}
                    strokeWidth={2}
                  />
                </span>
              </button>
            )}
          </div>
          {x.variants && x.variants.length > 0 && (
            <div
              className="answer-reveal"
              data-open={waysOpen}
              aria-hidden={!waysOpen}
              inert={!waysOpen}
            >
              <section aria-label="Also asked as" className="answer-reveal-body">
                <h2 className="pt-3 text-[12px] font-medium text-muted">Also asked as</h2>
                <ul className="mt-2 space-y-1.5">
                  {x.variants.map((v) => (
                    <li key={v} className="flex gap-2.5 text-[14px] leading-snug text-ink">
                      <span
                        aria-hidden="true"
                        className="mt-[7px] size-1.5 shrink-0 rounded-full bg-icon-muted"
                      />
                      <span>{v}</span>
                    </li>
                  ))}
                </ul>
              </section>
            </div>
          )}
        </div>
        <div className="flex shrink-0 items-center gap-1.5">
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
                starred ? 'text-ink-strong' : 'text-icon-muted hover:text-ink-strong',
              )}
            >
              <Star className="star-fill size-4" strokeWidth={1.75} />
            </button>
          </Tooltip>
        </div>
      </div>

      {/* A drill fills the rest of the screen down to the footer, its message box at the bottom */}
      <div ref={workRef} className={drilling ? 'mt-4 flex flex-1 flex-col' : 'mt-6'}>
        {drillMode ? (
          <DrillPanel
            key={x.id}
            question={x}
            startMode={drillMode}
            onClose={() => {
              focusAfterDrill.current = drillRef
              setDrillMode(null)
            }}
            onShowAnswer={() => {
              focusAfterDrill.current = answerToggleRef
              setDrillMode(null)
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
          />
        ) : (
          <div
            className={cn(
              'answer-surface rounded-xl border border-card-border-hover px-6 py-5 max-[700px]:px-4 max-[700px]:py-4',
              drilled && 'enter-rise',
            )}
          >
            {/* The drill, the answer's controls, then the answer: the source order is the visual
                order at every width, and showing the answer moves nothing above it. */}
            <DrillLauncher ref={drillRef} onStart={setDrillMode} className="answer-drill" />
            <div className="answer-header flex flex-wrap items-center justify-end gap-x-2 gap-y-1">
              <button
                ref={answerToggleRef}
                type="button"
                aria-expanded={revealed}
                aria-controls={answerId}
                onClick={() => setRevealed(!revealed)}
                className="ml-auto flex h-9 items-center gap-2 rounded-lg px-2.5 text-[13px] text-ink hover:bg-row"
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
                <p className="pt-4 text-[12px] font-medium text-muted">Ideal answer</p>
                <AnswerText
                  text={x.a}
                  className="max-w-[60ch] pt-1.5 text-[15px] leading-relaxed text-ink"
                />
                {x.keyPoints && x.keyPoints.length > 0 && <KeyPoints points={x.keyPoints} />}
              </div>
            </div>
          </div>
        )}
      </div>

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

      {/* Previous and next by name, pinned to the bottom of the screen so they never move. A drill
          pins its message box there instead (its arrows stay at the top). */}
      {!drilling && (
        <>
          <div className="h-10 shrink-0" />
          <nav
            aria-label="Previous and next question"
            className="sticky bottom-0 z-10 mt-auto flex h-[68px] shrink-0 items-center justify-between gap-6 border-t border-card-border bg-page"
          >
            {hasPrev ? (
              <StepLink
                direction="prev"
                question={list[index - 1]}
                onClick={() => onGo(index - 1)}
              />
            ) : (
              <span />
            )}
            {hasNext && (
              <StepLink
                direction="next"
                question={list[index + 1]}
                onClick={() => onGo(index + 1)}
              />
            )}
          </nav>
        </>
      )}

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
  )
  return page
}

function StepLink({
  direction,
  question,
  onClick,
}: {
  direction: 'prev' | 'next'
  question: Question
  onClick: () => void
}) {
  const next = direction === 'next'
  return (
    <button
      type="button"
      onClick={onClick}
      title={question.q}
      aria-label={`${next ? 'Next' : 'Previous'}: ${question.q}`}
      className={cn(
        'flex max-w-[48%] min-w-0 items-center gap-2 rounded-lg px-2 py-1.5 transition-colors hover:bg-row',
        next ? 'flex-row-reverse text-right' : 'text-left',
      )}
    >
      {next ? (
        <ChevronRight className="size-4 shrink-0 text-icon-muted" strokeWidth={2} />
      ) : (
        <ChevronLeft className="size-4 shrink-0 text-icon-muted" strokeWidth={2} />
      )}
      <span className="line-clamp-2 min-w-0 text-[13px] leading-snug font-medium text-ink-strong">
        {question.q}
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
                ? 'border-brand bg-brand-soft font-medium text-brand'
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
                      className="mt-0.5 size-3.5 shrink-0 fill-current text-ink-strong"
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
      <h2 className="text-[12px] font-medium text-muted">Key points to remember</h2>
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

const START_ICON = { voice: AudioLines, chat: Keyboard }

// One button: the drill starts in the way the student last answered (talking, by default), and
// they can switch inside it. The icon says which way it will start.
function DrillLauncher({
  ref,
  onStart,
  className,
}: {
  ref?: Ref<HTMLButtonElement>
  onStart: (mode: DrillMode) => void
  className?: string
}) {
  const mode = loadDrillMode()
  const Icon = START_ICON[mode]
  return (
    <button
      ref={ref}
      type="button"
      onClick={() => onStart(loadDrillMode())}
      className={cn(
        'flex h-9 items-center gap-2 rounded-lg bg-brand px-4 text-[13px] font-medium text-page hover:brightness-95',
        className,
      )}
    >
      <Icon className="size-4" strokeWidth={2} />
      Drill this question
    </button>
  )
}
