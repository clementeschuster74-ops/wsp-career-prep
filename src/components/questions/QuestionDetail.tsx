import {
  ArrowLeft,
  ArrowRight,
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  Eye,
  EyeOff,
  Flag,
  Keyboard,
  ListOrdered,
  ListPlus,
  NotebookPen,
  PenLine,
  SlidersHorizontal,
  Search,
  Trash2,
  X,
} from 'lucide-react'
import {
  Fragment,
  useCallback,
  useEffect,
  useEffectEvent,
  useId,
  useLayoutEffect,
  useRef,
  useState,
  type CSSProperties,
  type ReactNode,
  type RefObject,
} from 'react'
import { CHAPTERS, type Chapter } from '@/data/curriculum'
import {
  LIMITS,
  deleteMine,
  recordReveal,
  setNote,
  toggleStar,
  scoreBandOf,
  toggleTag,
  useProgress,
  type DrillRecord,
  type MyQuestion,
} from '@/data/progress'
import { SCORE_BANDS, TAGS, bandLabel, bandOf, type ScoreBand } from '@/data/questionMeta'
import { outOf10 } from '@/data/drill'
import { DIFFICULTIES, numberOf, type Question } from '@/data/questions'
import { BEHAVIORAL } from '@/data/mock'
import { findLesson } from '@/data/sessions'
import { openCoach } from '@/lib/coachBridge'
import { useDismiss } from '@/lib/dismiss'
import { hasChosenDrillMode, loadDrillMode, saveDrillMode, type DrillMode } from '@/lib/drillMode'
import { runSummary, type Run } from '@/lib/run'
import { exit, play, reducedMotion } from '@/lib/motion'
import { cn, normalize } from '@/lib/utils'
import { ActionMenu } from '@/components/shared/ActionMenu'
import { DialogCard, Modal } from '@/components/shared/Modal'
import { brandButton, quietButton } from '@/components/shared/buttons'
import { AnswerText } from './AnswerText'
import { DrillModeAsk } from './DrillModeAsk'
import { DrillPanel } from './DrillPanel'
import {
  CoachIcon,
  DifficultyIcon,
  MoreIcon,
  ScoreDot,
  SilverDefs,
  StarIcon,
  TAG_UI,
  Tooltip,
  Wordings,
} from './MetaIcons'
import { KeyPointList } from './KeyPoints'
import { ReportDialog } from './ReportProblem'
import { MyQuestionDialog } from './MyQuestionDialog'
import { Confirm } from '@/components/report/ProgressMenu'
import { AddToSetDialog } from './StudySets'

// One question on its own page, as a study card. `list` is the filtered list the student opened it
// from, so Back, Next, and Contents walk that same list. The answer stays hidden until they reveal
// it, so the card works for self-testing. Practicing with the Coach is their call: it opens beside
// the card from 1024px (full screen below), never on its own.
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

// The Question Bank's list around the question: its filters and Contents, a way back to the list.
export type Bank = {
  browsing: Browsing
  // The topic being browsed (or "My questions"), the same filters applied to any topic, and a way
  // to open a question from another topic (which then becomes the list being browsed).
  topic: string
  listFor: (topic: Chapter) => Question[]
  onSwitch: (topic: Chapter, question: Question) => void
  // Drops the filters but stays on this question; absent when nothing is filtered.
  onShowAll?: () => void
  onBack: () => void
  // All questions in the open question's topic, from the breadcrumb.
  onTopic: () => void
}

// A sealed drill has none of that: the question is limited to its set (`list`, in the order it
// started in), named here, with Back to where it was opened and a Finish after the last question.
export type Sealed = {
  name: string
  // Where Back and Finish return to ("Drills", "Progress")
  back: string
  run: Run
  onBack: () => void
  onFinish: () => void
}

// The parts of a revealed answer that open in place. Which are open is kept on this device and
// carries from question to question; one not chosen yet falls back to its default (isOpen).
type Part = 'full' | 'framework' | 'past'
type OpenParts = Partial<Record<Part, boolean>>
const OPEN_KEY = 'answerOpen'
const savedOpen = (): OpenParts => {
  try {
    const saved: unknown = JSON.parse(localStorage.getItem(OPEN_KEY) ?? '{}')
    return saved && typeof saved === 'object' ? (saved as OpenParts) : {}
  } catch {
    return {}
  }
}

export function QuestionDetail({
  autoDrill = false,
  list,
  index,
  bank,
  sealed,
  chapterOf,
  onGo,
  onOpenLesson,
}: {
  // Open with the Coach's drill already started (a ?drill=1 link from Progress or a study plan).
  autoDrill?: boolean
  list: Question[]
  index: number
  bank?: Bank
  sealed?: Sealed
  chapterOf: (q: Question) => string
  onGo: (index: number) => void
  onOpenLesson: (lessonId: string, from?: string) => void
}) {
  const progress = useProgress()
  const x = list[index]
  // Behavioral answers are coaching on how to build your own, not an answer to give.
  const coaching = chapterOf(x) === BEHAVIORAL
  const starred = !!progress.starred[x.id]
  // Every study session that covers this question, the main one first.
  const sessions = [...new Set([x.lesson, ...(x.lessons ?? [])])].flatMap((id) => {
    const found = findLesson(id)?.lesson
    return found ? [found] : []
  })
  // The part of the topic it belongs to, in the breadcrumb between the topic and the number.
  const section = findLesson(x.lesson)?.section.title
  const difficulty = DIFFICULTIES.find((d) => d.id === x.difficulty)?.label
  // The Coach's drill, in its panel. It opens only when asked, and stays open from question to
  // question.
  const [drillMode, setDrillMode] = useState<DrillMode | null>(() => (autoDrill ? 'chat' : null))
  const drilling = drillMode !== null
  // Every question starts with its answer hidden; Reveal or Hide sets the one on screen.
  const [shownFor, setShownFor] = useState<string | null>(null)
  const revealed = shownFor === x.id
  const answerId = useId()
  // How the latest drill went, and every saved attempt (the last six), newest first.
  const lastDrill = progress.drills[x.id]
  const band = scoreBandOf(lastDrill)
  const attempts = [...(lastDrill?.attempts ?? [])].filter((a) => a.points.length).reverse()
  // The student's private note, written from the … menu; the Note chip in the top row opens it.
  const note = progress.notes[x.id] ?? ''
  // Revealed, the answer is one column: the key points and tip, then the full answer, the
  // framework and past attempts, each open or closed on its own. With no key points the full
  // answer starts open, so a reveal never shows nothing.
  const [opened, setOpened] = useState(savedOpen)
  const isOpen = (part: Part) => opened[part] ?? (part === 'full' && !x.keyPoints?.length)
  const togglePart = (part: Part) => {
    const next = { ...opened, [part]: !isOpen(part) }
    setOpened(next)
    try {
      localStorage.setItem(OPEN_KEY, JSON.stringify(next))
    } catch {
      // Storage can be blocked; the choice then lasts while the page is open.
    }
  }
  const own = !!progress.mine[x.id]
  const answerRef = useRef<HTMLDivElement>(null)
  const answerToggleRef = useRef<HTMLButtonElement>(null)
  const setRevealed = useCallback(
    (show: boolean) => {
      if (!show && answerRef.current?.contains(document.activeElement))
        answerToggleRef.current?.focus()
      if (show) recordReveal(x.id)
      setShownFor(show ? x.id : null)
    },
    [x.id],
  )
  // Focus lands on the question when the page opens (not on the page body), and goes back to the
  // Coach button when the Coach closes.
  const titleRef = useRef<HTMLHeadingElement>(null)
  const titleId = useId()
  const coachRef = useRef<HTMLButtonElement>(null)
  const panelRef = useRef<HTMLDialogElement>(null)
  const panelId = useId()
  const refocus = useRef(false)
  useEffect(() => titleRef.current?.focus({ preventScroll: true }), [])
  useEffect(() => {
    if (drilling || !refocus.current) return
    refocus.current = false
    coachRef.current?.focus()
  }, [drilling])
  // Opens the Coach; with it already open, focus goes into it instead. The answer hides while the
  // Coach asks for one. It starts the way the student answers (typing or talking), asked once
  // before the first drill.
  const [askingMode, setAskingMode] = useState(false)
  const openDrill = () => {
    if (drilling) return panelRef.current?.querySelector('textarea')?.focus()
    if (!hasChosenDrillMode()) return setAskingMode(true)
    setShownFor(null)
    setDrillMode(loadDrillMode())
  }
  const startDrill = (mode: DrillMode) => {
    saveDrillMode(mode)
    setAskingMode(false)
    setShownFor(null)
    setDrillMode(mode)
  }
  // The panel plays its exit, then goes; focus moves back once it has.
  const endDrill = () => {
    refocus.current = true
    exit(panelRef.current, () => setDrillMode(null))
  }
  const tag = progress.tags[x.id]
  const [contentsOpen, setContentsOpen] = useState(false)
  const [finishing, setFinishing] = useState(false)
  const [noting, setNoting] = useState(false)
  // Opened from the Note chip and the note deleted, the chip is gone: focus goes back to the question
  useEffect(() => {
    if (!noting && document.activeElement === document.body)
      titleRef.current?.focus({ preventScroll: true })
  }, [noting])
  const prev = index > 0 ? list[index - 1] : undefined
  const next = index < list.length - 1 ? list[index + 1] : undefined

  // Moving to another question: its answer starts closed at once (rather than collapsing around the
  // new text), and only the question's text fades in: the card and its buttons stay solid, so
  // nothing blinks and Next stays under the pointer.
  const shownId = useRef(x.id)
  useLayoutEffect(() => {
    if (shownId.current === x.id) return
    shownId.current = x.id
    for (const el of document.querySelectorAll<HTMLElement>(
      '.question-detail :is(.answer-reveal, .question-title)',
    )) {
      el.style.transition = 'none'
      void el.offsetHeight
      el.style.transition = ''
    }
    play(titleRef.current, [{ opacity: 0 }, { opacity: 1 }], 'feedback')
  }, [x.id])

  // Arrow keys step through the list; Space or Enter (off any control) reveals or hides the answer;
  // Escape closes the docked Coach from anywhere on the page, once any open menu has closed.
  // Ignored while typing, in menus, and inside the Coach's panel (which handles its own Escape).
  const onKeyDown = useEffectEvent((e: KeyboardEvent) => {
    const el = e.target as HTMLElement
    // Handled already (arrows moving along a tab row)
    if (e.defaultPrevented || e.metaKey || e.ctrlKey || e.altKey) return
    if (el.closest('input, textarea, select, [contenteditable], dialog, [role="menu"]')) return
    if (e.key === 'Escape') {
      if (drilling && !document.querySelector('.question-main :is([role="menu"], .wsp-popover)'))
        endDrill()
    } else if (e.key === 'ArrowLeft' && prev) onGo(index - 1)
    else if (e.key === 'ArrowRight' && next) onGo(index + 1)
    else if (
      (e.key === ' ' || e.key === 'Enter') &&
      !el.closest(
        'button, a, summary, input, textarea, select, [role="tab"], [role="switch"], [role="menuitem"], [contenteditable]',
      )
    ) {
      e.preventDefault()
      setRevealed(!revealed)
    }
  })
  useEffect(() => {
    if (contentsOpen) return
    document.addEventListener('keydown', onKeyDown)
    return () => document.removeEventListener('keydown', onKeyDown)
  }, [contentsOpen])

  const position = `${(index + 1).toLocaleString()} of ${list.length.toLocaleString()}`
  const step =
    'flex h-11 items-center gap-2 rounded-full border text-[14px] font-medium transition-colors disabled:pointer-events-none disabled:opacity-40'
  const quiet = 'border-card-border-hover bg-surface text-ink-strong hover:bg-row'
  const brand = 'border-brand bg-brand font-semibold text-page hover:brightness-95'
  const markButton = 'flex size-11 items-center justify-center rounded-full transition-colors'
  return (
    <div className="question-detail mx-auto" data-coach={drilling || undefined}>
      <div className="question-main mx-auto flex w-full min-w-0 flex-col">
        <div className="flex min-h-14 items-center gap-1 py-1.5">
          <button
            type="button"
            onClick={sealed ? sealed.onBack : bank?.onBack}
            aria-label={`Back to ${sealed ? sealed.back : 'Questions'}`}
            className="-ml-1.5 flex h-11 shrink-0 items-center gap-1.5 rounded-[10px] pr-3 pl-1.5 text-[13.5px] font-medium text-muted transition-colors hover:bg-row hover:text-ink-strong"
          >
            <ChevronLeft aria-hidden="true" className="size-4" strokeWidth={2} />
            {sealed ? sealed.back : 'Questions'}
          </button>
          {sealed ? (
            <p className="min-w-0 flex-1 truncate text-right text-[13.5px] font-medium text-ink-strong tabular-nums">
              {sealed.name} · {position}
            </p>
          ) : (
            <span className="flex-1" />
          )}
          {bank && (
            <>
              {/* Which list this is, and its filters, folded into one button */}
              <FiltersMenu
                browsing={bank.browsing}
                position={position}
                onShowAll={bank.onShowAll}
              />
              <button
                type="button"
                onClick={() => setContentsOpen(true)}
                className="-mr-3 flex h-11 items-center gap-2 rounded-[10px] px-3 text-[13.5px] text-ink transition-colors hover:bg-row hover:text-ink-strong max-sm:min-w-11 max-sm:justify-center"
              >
                <ListOrdered aria-hidden="true" className="size-4" strokeWidth={2} />
                <span className="max-sm:sr-only">Contents</span>
              </button>
            </>
          )}
        </div>

        {/* One fixed frame, the same size and place for every question and in every state: where it
              sits and how the last drill went at the top; the student's actions and the way
              through the list pinned at the bottom; between them the question, then once revealed
              the answer, scrolling in place. Nothing here changes the card's size or position. */}
        <article
          aria-labelledby={titleId}
          className="question-card min-w-0 rounded-2xl border border-card-border bg-surface"
        >
          {/* One line whatever the question: the section gives way first, then the topic */}
          <div className="flex min-h-11 shrink-0 items-center gap-x-4 text-[13px] text-muted max-sm:gap-x-3">
            <nav aria-label="Breadcrumb" className="min-w-0">
              <ol className="flex min-w-0 items-center gap-2">
                <li className="min-w-0 truncate max-sm:min-w-11">
                  {bank ? (
                    <button
                      type="button"
                      onClick={bank.onTopic}
                      className="flex min-h-11 max-w-full items-center underline-offset-2 hover:text-ink-strong hover:underline"
                    >
                      {/* (a button's own text doesn't take an ellipsis) */}
                      <span className="truncate">{chapterOf(x)}</span>
                    </button>
                  ) : (
                    chapterOf(x)
                  )}
                </li>
                {section && (
                  <>
                    <li aria-hidden="true" className="text-icon-faint max-[480px]:hidden">
                      /
                    </li>
                    <li
                      className="min-w-0 shrink-[999] truncate max-[480px]:hidden"
                      title={section}
                    >
                      {section}
                    </li>
                  </>
                )}
                <li aria-hidden="true" className="text-icon-faint">
                  /
                </li>
                <li aria-current="page" className="shrink-0 font-semibold text-ink-strong">
                  {numberOf(x)}
                </li>
              </ol>
            </nav>
            <span className="flex min-h-11 shrink-0 items-center gap-1.5">
              <DifficultyIcon level={x.difficulty} />
              {/* Beside a last-drill chip, phones keep only the bars, so the number still fits */}
              <span className={cn(band !== 'none' && 'max-sm:sr-only')}>{difficulty}</span>
            </span>
            {/* How the last drill went: a chip in the row, so it never adds a line */}
            {band !== 'none' && <LastDrill band={band} record={lastDrill} />}
            {/* Right-aligned, in a slot of its own so the row doesn't shift when a note exists */}
            <div className="ml-auto flex shrink-0 items-center">
              {/* (on phones only once there is one: that room goes to the breadcrumb) */}
              <div className={cn('flex w-11 justify-end sm:w-[4.75rem]', !note && 'max-sm:w-0')}>
                {note && <NoteChip note={note} onOpen={() => setNoting(true)} />}
              </div>
              <Shortcuts />
            </div>
          </div>

          {/* What varies scrolls here, fading at its edges; the rest of the card never moves */}
          <div className="question-body">
            <div className="question-stage" data-revealed={revealed || undefined}>
              <h1
                ref={titleRef}
                id={titleId}
                tabIndex={-1}
                className="question-title mx-auto max-w-[620px] text-center font-semibold text-ink-strong"
              >
                {x.q}
              </h1>
              {x.variants && x.variants.length > 0 && (
                <OtherWordings key={x.id} variants={x.variants} />
              )}
            </div>

            <div
              ref={answerRef}
              id={answerId}
              className="answer-reveal"
              data-open={revealed}
              aria-hidden={!revealed}
              inert={!revealed}
            >
              {/* (6px of room each side, taken back by the margin, for the rows' focus rings: this
                  wrapper clips what overflows it) */}
              <div className="answer-reveal-body -mx-1.5 px-1.5">
                <div className="border-t border-card-border pt-5 pb-6">
                  {x.keyPoints && x.keyPoints.length > 0 && <KeyPoints points={x.keyPoints} />}
                  {x.coachTip && <CoachTip tip={x.coachTip} />}
                  <div className="mt-5 max-w-[66ch] divide-y divide-card-border border-y border-card-border first:mt-0 first:border-t-0">
                    <Disclosure
                      label={coaching ? 'How to answer' : 'Full answer'}
                      open={isOpen('full')}
                      onToggle={() => togglePart('full')}
                    >
                      <section aria-label={coaching ? 'How to answer' : 'Ideal answer'}>
                        <AnswerText
                          text={x.a}
                          className="max-w-[66ch] text-[16px] leading-[1.65] text-ink"
                        />
                      </section>
                    </Disclosure>
                    {x.framework && x.framework.length > 0 && (
                      <Disclosure
                        label="How to structure it"
                        open={isOpen('framework')}
                        onToggle={() => togglePart('framework')}
                      >
                        <Framework steps={x.framework} />
                      </Disclosure>
                    )}
                    {attempts.length > 0 && (
                      <Disclosure
                        label={`Your past attempts (${attempts.length})`}
                        open={isOpen('past')}
                        onToggle={() => togglePart('past')}
                      >
                        <PastAttempts attempts={attempts} question={x.q} />
                      </Disclosure>
                    )}
                  </div>
                </div>
              </div>
            </div>
          </div>

          {/* Reveal (primary, solid green) at the left; every icon together at the right: the
                student's own marks, quiet until set (Mastered or Weak, one at most, and the
                star), the Coach (secondary, a green icon), then the rest in a menu. */}
          <div className="flex flex-wrap items-center gap-x-2 gap-y-1.5">
            <button
              ref={answerToggleRef}
              type="button"
              aria-expanded={revealed}
              aria-controls={answerId}
              onClick={() => setRevealed(!revealed)}
              className={cn(
                // The same size either way, so nothing beside it moves
                'flex h-11 min-w-40 items-center justify-center gap-2 rounded-full px-4 text-[14.5px] transition-colors max-sm:h-12 max-sm:w-full',
                revealed
                  ? 'bg-row font-medium text-ink hover:bg-tab'
                  : 'bg-brand font-semibold text-page hover:brightness-95',
              )}
            >
              {revealed ? (
                <EyeOff aria-hidden="true" className="size-[18px]" strokeWidth={2} />
              ) : (
                <Eye aria-hidden="true" className="size-[18px]" strokeWidth={2} />
              )}
              {revealed ? 'Hide answer' : 'Reveal answer'}
            </button>
            <div className="-mr-2.5 ml-auto flex items-center">
              {/* Unmarked, the three marks are silver (MetaIcons: SilverDefs holds the gradient). */}
              <SilverDefs />
              {/* Crown, star, triangle: the student's original platform's order. */}
              {TAGS.map(({ id, label }) => {
                const on = tag === id
                const { icon: Icon, mark } = TAG_UI[id]
                const name = label.toLowerCase()
                return (
                  <Fragment key={id}>
                    <Tooltip label={on ? `Unmark ${name}` : `Mark as ${name}`}>
                      <button
                        type="button"
                        aria-pressed={on}
                        aria-label={`Mark as ${name}`}
                        onClick={() => toggleTag(x.id, id)}
                        className={cn(markButton, on && mark)}
                      >
                        <Icon silver={!on} className="mark-icon size-[34px]" />
                      </button>
                    </Tooltip>
                    {id === 'mastered' && (
                      <Tooltip label={starred ? 'Unstar' : 'Star'}>
                        <button
                          type="button"
                          aria-pressed={starred}
                          aria-label={starred ? 'Unstar question' : 'Star question'}
                          onClick={() => toggleStar(x.id)}
                          className={cn(markButton, starred && 'text-mark-star')}
                        >
                          <StarIcon silver={!starred} className="mark-icon size-[34px]" />
                        </button>
                      </Tooltip>
                    )}
                  </Fragment>
                )
              })}
              <Tooltip label="Ask Coach">
                <button
                  ref={coachRef}
                  type="button"
                  aria-label="Ask Coach about this question"
                  aria-haspopup="dialog"
                  aria-expanded={drilling}
                  aria-controls={panelId}
                  onClick={openDrill}
                  className={cn(markButton, 'text-brand')}
                >
                  <CoachIcon
                    silver={!drilling}
                    strokeWidth={1.5}
                    className="mark-icon size-[34px]"
                  />
                </button>
              </Tooltip>
              <MoreMenu
                question={x}
                note={note}
                own={progress.mine[x.id]}
                onNote={() => setNoting(true)}
                onDeleted={() => (sealed ? sealed.onBack : bank?.onBack)?.()}
              />
            </div>
          </div>

          {/* Back at the left, where this is in the middle, Next at the right, like the card's
                edges. Once the answer is showing, Next is the main action. On
                phones it's a bar fixed at the bottom of the screen, in the thumb's reach. */}
          <nav aria-label="Previous and next question" className="question-steps">
            <button
              type="button"
              disabled={!prev}
              onClick={() => onGo(index - 1)}
              aria-label={prev ? `Back to the previous question: ${prev.q}` : 'Back'}
              className={cn(step, quiet, 'pr-4 pl-3')}
            >
              <ArrowLeft aria-hidden="true" className="size-4" strokeWidth={2} />
              Back
            </button>
            <span className="shrink-0 text-center text-[13px] whitespace-nowrap text-muted tabular-nums">
              {position}
            </span>
            {/* A sealed drill ends here: Finish shows how it went and returns to where it began */}
            {sealed && !next ? (
              <button
                type="button"
                onClick={() => setFinishing(true)}
                className={cn(step, brand, 'pr-4 pl-4')}
              >
                Finish
              </button>
            ) : (
              <button
                type="button"
                disabled={!next}
                onClick={() => onGo(index + 1)}
                aria-label={next ? `Next question: ${next.q}` : 'Next'}
                className={cn(step, revealed && next ? brand : quiet, 'pr-3 pl-4')}
              >
                Next
                <ArrowRight aria-hidden="true" className="size-4" strokeWidth={2} />
              </button>
            )}
          </nav>
          {/* The card's side edges are Back and Next too, for the pointer (the keyboard has the
              buttons above and the arrow keys) */}
          {prev && (
            <button
              type="button"
              tabIndex={-1}
              aria-hidden="true"
              data-side="back"
              className="question-edge"
              onClick={() => onGo(index - 1)}
            >
              <ChevronLeft className="size-5" strokeWidth={2} />
            </button>
          )}
          {next && (
            <button
              type="button"
              tabIndex={-1}
              aria-hidden="true"
              data-side="next"
              className="question-edge"
              onClick={() => onGo(index + 1)}
            >
              <ChevronRight className="size-5" strokeWidth={2} />
            </button>
          )}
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

        {noting && <NotePanel question={x} note={note} onClose={() => setNoting(false)} />}

        {finishing && sealed && (
          <FinishDialog sealed={sealed} onClose={() => setFinishing(false)} />
        )}

        {contentsOpen && bank && (
          <Contents
            list={list}
            index={index}
            browsing={bank.browsing}
            topic={bank.topic}
            listFor={bank.listFor}
            onSwitch={(t, q) => {
              setContentsOpen(false)
              bank.onSwitch(t, q)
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

      {askingMode && <DrillModeAsk onPick={startDrill} />}
      {drillMode && (
        <CoachPanel ref={panelRef} id={panelId} onClose={endDrill}>
          <DrillPanel
            key={x.id}
            question={x}
            startMode={drillMode}
            // Answering with the answer on screen counts as helped
            answerShown={revealed}
            onClose={endDrill}
            // The AI Coach knows only the bank's questions.
            onOpenInCoach={
              own
                ? undefined
                : () => openCoach({ kind: 'question', id: x.number, answerShown: revealed })
            }
            // The next question's drill starts the way they were answering (e.g. still talking).
            onNext={
              next
                ? () => {
                    setDrillMode(loadDrillMode())
                    onGo(index + 1)
                  }
                : undefined
            }
            // Another question picked in the panel: it opens here, the panel staying open. One
            // outside this list opens in its own topic, as from Contents.
            // (None in a sealed drill, which stays on its set.)
            onSwitchQuestion={
              bank
                ? (q) => {
                    const at = list.findIndex((y) => y.id === q.id)
                    if (at >= 0) onGo(at)
                    // The picker offers only the bank's questions, which each have a topic.
                    else bank.onSwitch(chapterOf(q) as Chapter, q)
                  }
                : undefined
            }
          />
        </CoachPanel>
      )}
    </div>
  )
}

// What a sealed drill came to when its last question is done: how many were drilled, how many came
// up a band, how many are at Nailed It. Back returns to where the drill began.
function FinishDialog({ sealed, onClose }: { sealed: Sealed; onClose: () => void }) {
  const { drills } = useProgress()
  const r = runSummary(sealed.run, drills)
  const rows = [
    ['Drilled', `${r.drilled} of ${r.total}`],
    ['Came up a band', r.up],
    ['Nailed It', r.nailed],
  ]
  return (
    <DialogCard title={sealed.name} width={400} onClose={onClose}>
      <dl className="mt-3 divide-y divide-card-border border-y border-card-border text-[14px]">
        {rows.map(([label, value]) => (
          <div key={label} className="flex min-h-11 items-center justify-between gap-4">
            <dt className="text-card-body">{label}</dt>
            <dd className="font-medium text-ink-strong tabular-nums">{value}</dd>
          </div>
        ))}
      </dl>
      <div className="mt-5 flex justify-end">
        <button type="button" onClick={sealed.onFinish} className={cn(brandButton, 'px-5')}>
          Back to {sealed.back}
        </button>
      </div>
    </DialogCard>
  )
}

// The Coach's panel. From 1024px it docks beside the card and isn't modal, so the card stays in
// reach; narrower, it's modal and fills the screen. One dialog either way, so the drill inside
// carries on across a resize or a zoom over that line. Escape closes it (after the composer's
// menu, when that's open). The drill inside brings its own header and Close.
const WIDE = '(min-width: 1024px)'

// Docked, its left edge drags it wider or narrower (as the Resume Builder's panes do): arrow keys
// move that edge 16px (48px with Shift), Home and End go to the narrowest and widest, Enter or a
// double-click goes back to the default, and Escape cancels a drag. The width is remembered.
const WIDTH_KEY = 'coach-panel-width'
const MIN_WIDTH = 340
const maxWidth = () => Math.max(MIN_WIDTH, Math.round(window.innerWidth * 0.6))
const fit = (width: number) => Math.min(maxWidth(), Math.max(MIN_WIDTH, Math.round(width)))
function loadWidth() {
  try {
    const width = Number(localStorage.getItem(WIDTH_KEY))
    return width >= MIN_WIDTH ? width : null
  } catch {
    return null // Storage can be blocked; the default width applies.
  }
}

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
  const [width, setWidth] = useState(loadWidth)
  const [shown, setShown] = useState(MIN_WIDTH)
  const drag = useRef<{ x: number; from: number; saved: number | null } | null>(null)
  const resize = (next: number | null) => {
    setWidth(next)
    try {
      if (next === null) localStorage.removeItem(WIDTH_KEY)
      else localStorage.setItem(WIDTH_KEY, String(next))
    } catch {
      // Storage can be blocked; the width still applies until the page reloads.
    }
  }
  const endDrag = (cancel: boolean) => {
    if (cancel && drag.current) setWidth(drag.current.saved)
    else if (drag.current) resize(width)
    drag.current = null
  }
  useLayoutEffect(() => {
    const dialog = ref.current!
    const observer = new ResizeObserver(() => setShown(Math.round(dialog.offsetWidth)))
    observer.observe(dialog)
    return () => observer.disconnect()
  }, [ref])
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
      aria-label="Coach"
      className="coach-panel"
      style={width ? ({ '--coach-width': `${width}px` } as CSSProperties) : undefined}
      onCancel={(e) => {
        e.preventDefault()
        onClose()
      }}
      onKeyDown={(e) => {
        if (e.key !== 'Escape') return
        // An open menu inside takes the Escape; the panel stays
        if ((e.target as Element).closest('details[open]')) return e.preventDefault()
        // A modal panel closes through its cancel event
        if (!modal.current) onClose()
      }}
    >
      <div
        role="separator"
        aria-orientation="vertical"
        aria-label="Coach width"
        aria-valuemin={MIN_WIDTH}
        aria-valuemax={maxWidth()}
        aria-valuenow={width ?? shown}
        tabIndex={0}
        title="Drag to resize. Arrow keys work too; double-click resets."
        className="coach-resizer"
        onPointerDown={(e) => {
          if (e.button !== 0 || !e.isPrimary) return
          e.preventDefault()
          e.currentTarget.focus({ preventScroll: true })
          e.currentTarget.setPointerCapture(e.pointerId)
          drag.current = { x: e.clientX, from: ref.current!.offsetWidth, saved: width }
        }}
        onPointerMove={(e) => {
          if (drag.current) setWidth(fit(drag.current.from - (e.clientX - drag.current.x)))
        }}
        onPointerUp={() => endDrag(false)}
        onPointerCancel={() => endDrag(true)}
        onLostPointerCapture={() => endDrag(true)}
        onDoubleClick={() => resize(null)}
        onKeyDown={(e) => {
          if (e.key === 'Escape' && drag.current) {
            e.stopPropagation()
            return endDrag(true)
          }
          const now = width ?? shown
          const step = e.shiftKey ? 48 : 16
          const next = {
            ArrowLeft: now + step,
            ArrowRight: now - step,
            Home: MIN_WIDTH,
            End: maxWidth(),
          }[e.key]
          if (e.key === 'Enter') resize(null)
          else if (next !== undefined) resize(fit(next))
          else return
          e.preventDefault()
        }}
      />
      {children}
    </dialog>
  )
}

// "…" after the Coach: the question's tertiary actions, Leave a note, Add to set and Report a
// problem (on the student's own question, Edit and Delete instead), each opening its dialog over
// the page.
function MoreMenu({
  question,
  note,
  own,
  onNote,
  onDeleted,
}: {
  question: Question
  note: string
  own?: MyQuestion
  onNote: () => void
  onDeleted: () => void
}) {
  const [open, setOpen] = useState<'report' | 'set' | 'edit' | 'delete' | null>(null)
  const close = () => setOpen(null)
  return (
    <>
      <ActionMenu
        label="More actions"
        icon={<MoreIcon silver className="mark-icon size-[34px]" />}
        actions={[
          {
            icon: NotebookPen,
            label: note ? 'Edit note' : 'Add note',
            onSelect: onNote,
          },
          { icon: ListPlus, label: 'Add to set…', onSelect: () => setOpen('set') },
          ...(own
            ? [
                { icon: PenLine, label: 'Edit question', onSelect: () => setOpen('edit') },
                { icon: Trash2, label: 'Delete question', onSelect: () => setOpen('delete') },
              ]
            : [{ icon: Flag, label: 'Report a problem', onSelect: () => setOpen('report') }]),
        ]}
      />
      {open === 'report' && <ReportDialog question={question} onClose={close} />}
      {open === 'set' && <AddToSetDialog question={question} onClose={close} />}
      {open === 'edit' && own && <MyQuestionDialog question={own} onClose={close} />}
      {open === 'delete' && own && (
        <Confirm
          title={`Delete ${own.number}?`}
          action="Delete"
          onConfirm={() => {
            deleteMine(own.id)
            onDeleted()
          }}
          onClose={close}
        >
          It goes from this browser with your note, marks, sets and drill history on it.
        </Confirm>
      )}
    </>
  )
}

// In the card's top row once there is a note: opens it; hovering or focusing shows its first line.
function NoteChip({ note, onOpen }: { note: string; onOpen: () => void }) {
  const id = useId()
  const first = note.trim().split('\n')[0]
  return (
    <Tooltip
      id={id}
      label={first.length > 90 ? `${first.slice(0, 90)}…` : first}
      side="bottom-end"
      wrap
    >
      <button
        type="button"
        aria-label="Edit note"
        aria-describedby={id}
        onClick={onOpen}
        className="flex min-h-11 min-w-11 items-center justify-center gap-1.5 rounded-md px-1 text-[13px] transition-colors hover:text-ink-strong"
      >
        <NotebookPen aria-hidden="true" className="size-3.5" strokeWidth={1.75} />
        <span className="max-sm:sr-only">Note</span>
      </button>
    </Tooltip>
  )
}

// The question's private note, in a panel docked to the right edge (a bottom sheet on phones), so
// the card stays where it is. It saves as you type (after a short pause, and when it closes), so
// there's no Save: a quiet "Saved" says so. Delete note clears it. The AI Coach reads it.
const NOTE_PAUSE = 400
function NotePanel({
  question,
  note,
  onClose,
}: {
  question: Question
  note: string
  onClose: () => void
}) {
  const [draft, setDraft] = useState(note)
  const [saved, setSaved] = useState(false)
  const pending = useRef<{ text: string; timer: number } | null>(null)
  const field = useRef<HTMLTextAreaElement>(null)
  const fieldId = useId()
  const hintId = useId()
  const id = numberOf(question)
  const save = (text: string) => {
    if (pending.current) window.clearTimeout(pending.current.timer)
    pending.current = null
    setNote(question.id, text)
  }
  const change = (text: string) => {
    setDraft(text)
    setSaved(false)
    if (pending.current) window.clearTimeout(pending.current.timer)
    pending.current = {
      text,
      timer: window.setTimeout(() => {
        save(text)
        setSaved(true)
      }, NOTE_PAUSE),
    }
  }
  // Closing keeps what was typed since the last pause.
  useEffect(
    () => () => {
      if (pending.current) {
        window.clearTimeout(pending.current.timer)
        setNote(question.id, pending.current.text)
      }
    },
    [question.id],
  )
  return (
    <Modal label={`Note on ${id}`} drawer className="note-modal" onClose={onClose}>
      <div className="note-panel flex h-full w-[380px] max-w-full flex-col border-l border-card-border bg-surface shadow-lg">
        <div className="flex items-start gap-3 border-b border-card-border px-5 pt-3 pb-3">
          <div className="min-w-0 flex-1 pt-1">
            <p className="text-[15px] font-semibold text-ink-strong">
              Note <span className="font-medium text-muted">{id}</span>
            </p>
            <p className="truncate text-[13px] text-card-body" title={question.q}>
              {question.q}
            </p>
          </div>
          <button
            type="button"
            aria-label="Close note"
            data-close
            className="-mr-2 flex size-11 shrink-0 items-center justify-center rounded-lg text-icon-muted hover:bg-row hover:text-ink-strong"
          >
            <X className="size-4" strokeWidth={2} />
          </button>
        </div>
        <div className="flex min-h-0 flex-1 flex-col px-5 pt-4 pb-4">
          <label htmlFor={fieldId} className="sr-only">
            Note
          </label>
          <textarea
            ref={field}
            id={fieldId}
            value={draft}
            maxLength={LIMITS.note}
            // (Modal puts focus here, once it has noted where to return it)
            aria-describedby={hintId}
            placeholder="What to remember, a mistake you made, how you'd say it…"
            onChange={(e) => change(e.target.value)}
            className="question-note block min-h-32 w-full flex-1 rounded-lg border border-control-border bg-surface px-3 py-2.5 text-[14px] leading-normal text-ink placeholder:text-placeholder"
          />
          <p id={hintId} className="mt-2 text-[12px] text-muted">
            Saved on this device. When you practice this question, it’s sent to the AI Coach with
            your answer.
          </p>
          {/* A fixed row, so nothing moves as it saves or when Delete appears */}
          <div className="mt-1 flex min-h-11 items-center gap-3 text-[12.5px] text-muted">
            <span role="status" className={cn('min-w-12', !saved && 'invisible')}>
              {saved ? 'Saved' : ''}
            </span>
            {draft.length >= LIMITS.note - 200 && (
              <span className="tabular-nums">
                {draft.length} / {LIMITS.note}
              </span>
            )}
            {draft && (
              <button
                type="button"
                onClick={() => {
                  setDraft('')
                  save('')
                  setSaved(true)
                  field.current?.focus()
                }}
                className={cn(
                  quietButton,
                  'ml-auto min-h-11 px-3 text-[13.5px] font-medium text-weak',
                )}
              >
                Delete note
              </button>
            )}
          </div>
        </div>
      </div>
    </Modal>
  )
}

// "Shortcuts" at the card's bottom right (from 640px): a small popover over it listing the page's keys.
function Shortcuts() {
  const [open, setOpen] = useState(false)
  const rootRef = useRef<HTMLDivElement>(null)
  const buttonRef = useRef<HTMLButtonElement>(null)
  const panelRef = useRef<HTMLDivElement>(null)
  const panelId = useId()
  const close = (refocus: boolean) => {
    exit(panelRef.current, () => setOpen(false))
    if (refocus) buttonRef.current?.focus()
  }
  useDismiss(open, rootRef, close)
  return (
    <div ref={rootRef} className="relative -mr-2.5 ml-auto max-sm:hidden">
      <button
        ref={buttonRef}
        type="button"
        aria-expanded={open}
        aria-controls={open ? panelId : undefined}
        onClick={() => (open ? close(false) : setOpen(true))}
        className="flex h-11 items-center gap-1.5 rounded-[10px] px-2.5 text-[12.5px] text-muted transition-colors hover:bg-row hover:text-ink-strong"
      >
        <Keyboard aria-hidden="true" className="size-[15px]" strokeWidth={1.75} />
        Shortcuts
      </button>
      {open && (
        <div
          ref={panelRef}
          id={panelId}
          role="dialog"
          aria-label="Keyboard shortcuts"
          className="wsp-popover question-keys absolute top-full right-0 z-30 mt-2 w-max rounded-xl border border-card-border bg-surface p-4 shadow-lg"
        >
          <dl className="grid grid-cols-[auto_auto] items-center gap-x-5 gap-y-2.5 text-[13px]">
            <dt className="flex gap-1">
              <kbd aria-label="Left arrow">←</kbd>
              <kbd aria-label="Right arrow">→</kbd>
            </dt>
            <dd className="text-ink">Previous or next question</dd>
            <dt>
              <kbd>Space</kbd>
            </dt>
            <dd className="text-ink">Reveal or hide the answer</dd>
            <dt>
              <kbd>Esc</kbd>
            </dt>
            <dd className="text-ink">Close the Coach</dd>
          </dl>
        </div>
      )}
    </div>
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
  topic: string
  listFor: (topic: Chapter) => Question[]
  onSwitch: (topic: Chapter, question: Question) => void
  chapterOf: (q: Question) => string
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
  // Only topics can be picked, so another one shown is always a topic.
  const shownList = otherTopic ? listFor(shownTopic as Chapter) : list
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
            className="touch-target flex size-7 items-center justify-center rounded-md text-icon-muted hover:bg-row hover:text-ink-strong"
          >
            <X className="size-4" strokeWidth={2} />
          </button>
        </div>
        <select
          aria-label="Topic"
          value={shownTopic}
          onChange={(e) => setShownTopic(e.target.value)}
          className="mx-5 mb-2.5 h-9 rounded-lg border border-control-border bg-surface px-2.5 text-[13px] font-medium text-ink-strong"
        >
          {!CHAPTERS.includes(topic as Chapter) && <option value={topic}>{topic}</option>}
          {CHAPTERS.map((c) => (
            <option key={c} value={c}>
              {c}
            </option>
          ))}
        </select>
        <BrowsingLine
          browsing={{
            scope: otherTopic ? shownTopic : browsing.scope,
            filters: browsing.filters.map((f) => ({ key: f.key, label: f.label, icon: f.icon })),
          }}
          position={`${shownList.length.toLocaleString()} ${shownList.length === 1 ? 'question' : 'questions'}`}
          className="mx-5 mb-3"
        />
        <div className="mx-5 mb-2 flex items-center gap-2">
          <label className="touch-target flex min-h-9 min-w-0 flex-1 items-center gap-2 rounded-lg border border-control-border px-3">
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
          {/* The star alone, as in the Question Bank's toolbar: empty until on, then filled */}
          <Tooltip label="Your saved questions">
            <button
              type="button"
              aria-pressed={starredOnly}
              aria-label="Starred"
              onClick={() => setStarredOnly((v) => !v)}
              className="touch-target flex size-9 shrink-0 items-center justify-center rounded-lg border border-control-border text-ink transition-colors hover:bg-row"
            >
              <StarIcon className="star-fill size-[18px]" />
            </button>
          </Tooltip>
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
                  onClick={() => (otherTopic ? onSwitch(shownTopic as Chapter, x) : onPick(i))}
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
                    <StarIcon
                      role="img"
                      aria-hidden={false}
                      aria-label="Starred"
                      className="mt-0.5 size-3.5 shrink-0 fill-current text-mark-star"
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

// In the card's top row once it's been drilled: how the latest drill went, as its band and a dot
// ("Almost There last time"), and on hover or focus the one thing to work on: what the AI scored
// it missed (in general terms, never the answer).
function LastDrill({ band, record }: { band: ScoreBand; record?: DrillRecord }) {
  const id = useId()
  const last = record?.attempts?.at(-1)
  const takeaway = last?.takeaway?.trim()
  const hinted = !!last?.hinted && band !== 'shaky'
  const when = new Date(last?.at ?? record?.at ?? 0).toLocaleDateString('en-US', {
    month: 'short',
    day: 'numeric',
  })
  const tip =
    band === 'shaky'
      ? takeaway || 'Drill it again to firm it up.'
      : band === 'almost'
        ? takeaway ||
          (hinted ? 'Drill it without a hint to nail it.' : 'One more clean run nails it.')
        : `You nailed this on ${when}. Drill it again anytime to keep it fresh.`
  return (
    <Tooltip id={id} label={tip} side="bottom-end" wrap>
      <span
        tabIndex={0}
        aria-describedby={id}
        className="flex min-h-11 min-w-0 items-center gap-1.5 rounded-md whitespace-nowrap"
      >
        <ScoreDot band={band} />
        <span>
          {SCORE_BANDS.find((b) => b.id === band)?.label}
          <span className="max-[480px]:sr-only"> last time{hinted && ' · with a hint'}</span>
        </span>
      </span>
    </Tooltip>
  )
}

// Every saved attempt, newest first: when, how it went, and what it missed.
function PastAttempts({
  attempts,
  question,
}: {
  attempts: DrillRecord['attempts'] & {}
  question: string
}) {
  return (
    <section aria-label="Past attempts" className="max-w-[66ch]">
      <ol className="divide-y divide-card-border">
        {attempts.map((a) => (
          <li key={a.at} className="flex gap-3 py-2.5 text-[14px] leading-snug">
            <span className="w-14 shrink-0 text-muted tabular-nums">
              {new Date(a.at).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })}
            </span>
            <span className="min-w-0">
              <span className="flex items-center gap-1.5 font-medium text-ink-strong">
                <ScoreDot band={bandOf(outOf10(a.points, a.helped, a.delivery, a.hinted))} />
                {bandLabel(outOf10(a.points, a.helped, a.delivery, a.hinted))}
                {a.helped ? (
                  <span className="font-normal text-muted">· with help</span>
                ) : (
                  a.hinted && <span className="font-normal text-muted">· with a hint</span>
                )}
              </span>
              {a.takeaway && <span className="mt-0.5 block text-card-body">{a.takeaway}</span>}
              {a.wording && a.wording !== question && (
                <span className="mt-0.5 block text-muted">Asked as: {a.wording}</span>
              )}
            </span>
          </li>
        ))}
      </ol>
    </section>
  )
}

// The order to say it in (Scott's answer framework), numbered in the text's own color.
function Framework({ steps }: { steps: string[] }) {
  return (
    <section aria-label="Answer framework" className="max-w-[66ch]">
      <ol className="space-y-2">
        {steps.map((step, i) => (
          <li key={step} className="flex gap-3 text-[14.5px] leading-normal text-ink">
            <span aria-hidden="true" className="w-4 shrink-0 text-right text-muted tabular-nums">
              {i + 1}
            </span>
            <span>{step}</span>
          </li>
        ))}
      </ol>
    </section>
  )
}

// A chevron that turns over while what it opens is open.
function Chevron({ open, className }: { open: boolean; className: string }) {
  return (
    <ChevronDown
      aria-hidden="true"
      strokeWidth={2}
      className={cn(
        'shrink-0 transition-transform duration-200 motion-reduce:transition-none',
        open && 'rotate-180',
        className,
      )}
    />
  )
}

// The other ways the question is asked belong to the question, not the answer: a quiet toggle
// under its title that opens them in place, before or after revealing. Keyed by the question, so
// each one starts closed.
function OtherWordings({ variants }: { variants: string[] }) {
  const [open, setOpen] = useState(false)
  const id = useId()
  return (
    <div className="mt-1 text-center">
      <button
        type="button"
        aria-expanded={open}
        aria-controls={id}
        onClick={() => setOpen(!open)}
        className="inline-flex min-h-11 items-center gap-1 rounded-lg px-2 text-[13px] text-muted underline-offset-4 transition-colors hover:text-brand hover:underline"
      >
        Other wordings
        <Chevron open={open} className="size-3.5" />
      </button>
      <Wordings id={id} variants={variants} open={open} className="max-w-[66ch] text-left" />
    </div>
  )
}

// A part of the answer that opens in place under its own hairline row: the label and a chevron.
// Each opens and closes on its own, so two can be read side by side. Opening one scrolls it into
// view once it has grown (at once under reduced motion): the card's body is a fixed frame, so a
// part opened near its bottom edge would otherwise open out of sight.
function Disclosure({
  label,
  open,
  onToggle,
  children,
}: {
  label: string
  open: boolean
  onToggle: () => void
  children: ReactNode
}) {
  const panelId = useId()
  const itemRef = useRef<HTMLDivElement>(null)
  const panelRef = useRef<HTMLDivElement>(null)
  const toggle = () => {
    onToggle()
    const panel = panelRef.current
    if (open || !panel) return
    const show = () => itemRef.current?.scrollIntoView?.({ block: 'nearest', behavior: 'smooth' })
    if (reducedMotion()) {
      requestAnimationFrame(show)
      return
    }
    const grown = (e: TransitionEvent) => {
      if (e.target !== panel || e.propertyName !== 'grid-template-rows') return
      panel.removeEventListener('transitionend', grown)
      show()
    }
    panel.addEventListener('transitionend', grown)
  }
  return (
    <div ref={itemRef} className="scroll-mb-8">
      <button
        type="button"
        aria-expanded={open}
        aria-controls={panelId}
        onClick={toggle}
        className="flex min-h-11 w-full items-center justify-between gap-3 rounded-lg text-left text-[14px] font-semibold text-ink-strong transition-colors hover:text-brand"
      >
        {label}
        <Chevron open={open} className="size-4 text-icon-muted" />
      </button>
      <div
        ref={panelRef}
        id={panelId}
        className="answer-reveal"
        data-open={open}
        aria-hidden={!open}
        inert={!open}
      >
        <div className="answer-reveal-body">
          <div className="pt-1 pb-4">{children}</div>
        </div>
      </div>
    </div>
  )
}

// One line from the coach on how to land it.
function CoachTip({ tip }: { tip: string }) {
  return (
    <section aria-label="Coaching tip" className="mt-5 max-w-[66ch] first:mt-0">
      <h2 className="question-card-label mb-2">Coaching tip</h2>
      <p className="text-[14.5px] leading-relaxed text-ink">{tip}</p>
    </section>
  )
}

// The must-say points.
function KeyPoints({ points }: { points: string[] }) {
  return (
    <section aria-label="Key points to remember" className="max-w-[66ch]">
      <KeyPointList points={points} />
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
  // and the button sits at the left edge (phones, zoom), and is no wider than the room on that side.
  const [alignLeft, setAlignLeft] = useState(false)
  const [room, setRoom] = useState(640)
  const rootRef = useRef<HTMLDivElement>(null)
  const buttonRef = useRef<HTMLButtonElement>(null)
  const panelRef = useRef<HTMLDivElement>(null)
  // It fades out before it unmounts.
  const close = (escape: boolean) => {
    exit(panelRef.current, () => setOpen(false))
    if (escape) buttonRef.current?.focus()
  }
  useDismiss(open, rootRef, close)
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
          const left = r.left + r.width / 2 < window.innerWidth / 2
          setAlignLeft(left)
          setRoom(left ? window.innerWidth - r.left - 12 : r.right - 12)
          if (open) close(false)
          else setOpen(true)
        }}
        className={cn(
          'flex h-11 items-center gap-2 rounded-[10px] px-3 text-[13.5px] transition-colors hover:bg-row hover:text-ink-strong max-sm:min-w-11 max-sm:justify-center',
          open ? 'bg-row text-ink-strong' : 'text-ink',
        )}
      >
        <SlidersHorizontal aria-hidden="true" className="size-4" strokeWidth={2} />
        <span className="max-sm:sr-only">Filters</span>
        {on > 0 && (
          <span
            aria-hidden="true"
            className="enter-pop flex h-4 min-w-4 items-center justify-center rounded-full bg-ink-strong px-1 text-[10.5px] font-semibold text-on-ink tabular-nums"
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
            'wsp-popover absolute top-full z-30 mt-2 flex w-max flex-col items-start gap-3 rounded-xl border border-card-border bg-surface p-4 shadow-lg',
            alignLeft ? 'left-0' : 'right-0',
          )}
          style={{ maxWidth: Math.min(640, room) }}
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
