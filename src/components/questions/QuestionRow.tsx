import { ChevronRight, MessagesSquare, NotebookPen } from 'lucide-react'
import { Fragment, memo, useId, useRef, useState } from 'react'
import { lastScore, scoreBandOf, toggleStar, toggleTag, type DrillRecord } from '@/data/progress'
import { numberOf, type Question } from '@/data/questions'
import { TAGS, bandLabel, type ListTier, type Tag } from '@/data/questionMeta'
import { cn } from '@/lib/utils'
import {
  MetaIcon,
  QuestionMeta,
  ScoreDot,
  StarIcon,
  TAG_UI,
  Tooltip,
  Wordings,
  ToggleChip,
} from './MetaIcons'
import { AnswerText } from './AnswerText'

// The whole row shows its answer inline (open, row and answer are one card); its wordings open under the question.
// The crown and triangle tag it Mastered or Weak (the student's call; its score, shown read-only,
// comes only from drills), the star saves it and the arrow opens the question's page. A row whose
// question and marks are the same isn't drawn again when its list is (a key typed in the search).
export const QuestionRow = memo(function QuestionRow({
  question: x,
  tier,
  notAsked,
  starred,
  tag,
  drill,
  note,
  quickOpen,
  onQuickToggle,
  onOpen,
}: {
  question: Question
  // How often it's asked for the role, shown left of the difficulty.
  tier?: ListTier | 'other'
  // Set when the question is never asked for the role (shown only on request): what to tag it.
  notAsked?: string
  starred: boolean
  tag?: Tag
  drill?: DrillRecord
  // The student's private note on it, shown with its answer.
  note?: string
  quickOpen: boolean
  // Shows this question's answer in the list (its id), or none (null).
  onQuickToggle: (id: string | null) => void
  onOpen: (x: Question) => void
}) {
  const panelId = useId()
  const wordingsId = useId()
  const [waysOpen, setWaysOpen] = useState(false)
  // A row's wordings are built once its chip is pointed at or focused, so a long list stays light
  // and the first opening still animates.
  const [waysReady, setWaysReady] = useState(false)
  const rowRef = useRef<HTMLButtonElement>(null)
  const closeAnswer = () => {
    onQuickToggle(null)
    rowRef.current?.focus()
  }
  const score = lastScore(drill)
  const icon =
    'relative flex size-11 shrink-0 items-center justify-center rounded-full transition-colors max-[700px]:rounded-md'

  return (
    <li
      data-open={quickOpen || undefined}
      // Open, the header and its answer are one card; closed, only the hover tints the row
      className={cn(
        'rounded-card border border-transparent transition-colors',
        quickOpen && 'border-card-border bg-surface',
      )}
      onKeyDown={(event) => {
        if (quickOpen && event.key === 'Escape') {
          event.stopPropagation()
          closeAnswer()
        }
      }}
    >
      <div
        className={cn(
          'question-row-main relative flex items-center gap-1 px-3 transition-colors',
          quickOpen ? 'rounded-card' : 'rounded-lg hover:bg-row',
        )}
      >
        <div className="question-row-summary mr-2 min-w-0 flex-1 py-5">
          {/* Its click area stretches over the row; the wordings, star and arrow sit above it */}
          <button
            ref={rowRef}
            type="button"
            aria-expanded={quickOpen}
            aria-controls={panelId}
            onClick={() => onQuickToggle(quickOpen ? null : x.id)}
            className={cn(
              'flex w-full items-start gap-3 text-left after:absolute after:inset-0',
              quickOpen ? 'after:rounded-card' : 'after:rounded-lg',
            )}
          >
            {/* Permanent number, the same under any filter */}
            <span className="mt-[2.5px] w-[62px] shrink-0 text-[13px] font-medium whitespace-nowrap text-muted tabular-nums">
              {numberOf(x)}
            </span>
            <span className="min-w-0 flex-1 text-[15px] leading-[1.55] font-medium text-ink-strong">
              {x.q}
            </span>
          </button>
          <div
            onPointerEnter={() => setWaysReady(true)}
            onFocus={() => setWaysReady(true)}
            // The icons' tooltips sit above the row's stretched button, so a click on one still
            // opens the answer (the keyboard has the row's own button)
            onClick={(e) => {
              if (!(e.target as Element).closest('button')) onQuickToggle(quickOpen ? null : x.id)
            }}
            // Every item is as tall as the wordings chip, so the line sits the same distance under
            // the question whether or not the chip shares it.
            className="question-row-meta relative mt-1 ml-[74px] flex flex-wrap items-center gap-x-3 gap-y-1.5 *:min-h-7"
          >
            <QuestionMeta question={x} tier={tier} notAsked={notAsked} hideWays />
            {x.variants && x.variants.length > 0 && (
              <ToggleChip
                icon={MessagesSquare}
                label={`${x.variants.length + 1} wordings`}
                open={waysOpen}
                onToggle={() => setWaysOpen((o) => !o)}
                controls={wordingsId}
              />
            )}
            {score !== undefined && (
              <MetaIcon label={bandLabel(score)}>
                <ScoreDot band={scoreBandOf(drill)} className="size-4" />
              </MetaIcon>
            )}
            {note && (
              <MetaIcon label="Your note">
                <NotebookPen
                  aria-hidden="true"
                  className="size-4 text-icon-muted"
                  strokeWidth={1.75}
                />
              </MetaIcon>
            )}
          </div>
          {x.variants && x.variants.length > 0 && (waysReady || waysOpen) && (
            <Wordings
              id={wordingsId}
              variants={x.variants}
              open={waysOpen}
              className="question-row-meta relative ml-[74px] max-w-[60ch]"
            />
          )}
        </div>
        {/* Lined up with the question's first line */}
        <div className="question-row-actions relative mt-2.5 flex items-center gap-0.5 self-start max-[900px]:mt-0">
          {TAGS.map(({ id, label }) => {
            const on = tag === id
            const { icon: Icon, mark, filled } = TAG_UI[id]
            const name = label.toLowerCase()
            // Crown, star, triangle: the student's original platform's order.
            return (
              <Fragment key={id}>
                <Tooltip label={on ? `Unmark ${name}` : `Mark as ${name}`}>
                  <button
                    type="button"
                    aria-pressed={on}
                    aria-label={`Mark as ${name}`}
                    onClick={() => toggleTag(x.id, id)}
                    className={cn(icon, on ? mark : 'text-ink hover:text-ink-strong')}
                  >
                    <Icon
                      aria-hidden="true"
                      className={cn('mark-icon size-[26px]', on && filled && 'fill-current')}
                      strokeWidth={1.75}
                    />
                  </button>
                </Tooltip>
                {id === 'mastered' && (
                  <Tooltip label={starred ? 'Unstar' : 'Star'}>
                    <button
                      type="button"
                      aria-pressed={starred}
                      aria-label={starred ? 'Unstar question' : 'Star question'}
                      onClick={() => toggleStar(x.id)}
                      className={cn(
                        icon,
                        starred ? 'text-ink-strong' : 'text-ink hover:text-ink-strong',
                      )}
                    >
                      <StarIcon className="star-fill mark-icon size-[26px]" />
                    </button>
                  </Tooltip>
                )}
              </Fragment>
            )
          })}
          {/* Its bubble ends at the row's right edge, so it can't run off a phone */}
          <Tooltip label="Open question" side="top-end">
            <button
              type="button"
              aria-label={`Open question ${numberOf(x)}`}
              onClick={() => onOpen(x)}
              className={cn(icon, 'text-icon-muted hover:text-ink-strong')}
            >
              <ChevronRight aria-hidden="true" className="mark-icon size-6" strokeWidth={1.75} />
            </button>
          </Tooltip>
        </div>
      </div>

      <div
        id={panelId}
        role="region"
        aria-label={`Answer for ${numberOf(x)}`}
        aria-hidden={!quickOpen}
        inert={!quickOpen}
        data-open={quickOpen}
        className="answer-reveal"
      >
        <div className="answer-reveal-body">
          <div className="question-row-answer mr-3 mb-4 ml-[87px] max-w-[60ch] pt-3">
            <AnswerText text={x.a} className="text-[15px] leading-relaxed text-ink" />
            {note && (
              <p className="mt-5 flex gap-2.5 text-[15px] leading-relaxed whitespace-pre-line text-ink">
                <NotebookPen
                  aria-hidden="true"
                  className="mt-1 size-4 shrink-0 text-icon-muted"
                  strokeWidth={1.75}
                />
                <span className="sr-only">Your note: </span>
                <span className="min-w-0">{note}</span>
              </p>
            )}
          </div>
        </div>
      </div>
    </li>
  )
})
