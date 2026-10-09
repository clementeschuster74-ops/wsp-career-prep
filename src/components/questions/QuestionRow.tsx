import { ChevronRight, Eye, EyeOff, Star } from 'lucide-react'
import { useId, useRef } from 'react'
import { toggleStar } from '@/data/progress'
import { numberOf, type Question } from '@/data/questions'
import type { ListTier } from '@/data/questionMeta'
import { popStar } from '@/lib/motion'
import { cn } from '@/lib/utils'
import { QuestionMeta, Tooltip } from './MetaIcons'
import { AnswerText } from './AnswerText'

// The whole row opens the question; the eye alone shows its answer inline, and the star saves it.
export function QuestionRow({
  question: x,
  tier,
  starred,
  quickOpen,
  onQuickToggle,
  onOpen,
}: {
  question: Question
  // How often it's asked for the role, shown left of the difficulty.
  tier?: ListTier | 'other'
  starred: boolean
  quickOpen: boolean
  onQuickToggle: (open: boolean) => void
  onOpen: () => void
}) {
  const panelId = useId()
  const eyeRef = useRef<HTMLButtonElement>(null)
  const closeAnswer = () => {
    onQuickToggle(false)
    eyeRef.current?.focus()
  }
  const icon =
    'relative flex size-8 shrink-0 items-center justify-center rounded-md transition-colors'

  return (
    <li
      onKeyDown={(event) => {
        if (quickOpen && event.key === 'Escape') {
          event.stopPropagation()
          closeAnswer()
        }
      }}
    >
      <div
        className={cn(
          'question-row-main relative flex items-center gap-1 px-3 transition-colors hover:bg-row',
          quickOpen && 'bg-tab',
        )}
      >
        {/* Its click area stretches over the row; the eye and star sit above it */}
        <button
          type="button"
          onClick={onOpen}
          className="question-row-summary mr-2 flex min-w-0 flex-1 items-start gap-3 py-5 text-left after:absolute after:inset-0"
        >
          {/* Permanent number, the same under any filter */}
          <span className="mt-[2.5px] w-[62px] shrink-0 text-[12px] font-medium whitespace-nowrap text-muted tabular-nums">
            {numberOf(x)}
          </span>
          <span className="min-w-0 flex-1">
            <span className="block text-[15px] leading-[1.55] font-medium text-ink-strong">
              {x.q}
            </span>
            <QuestionMeta question={x} tier={tier} className="mt-1" />
          </span>
        </button>
        <Tooltip label={quickOpen ? 'Hide answer' : 'Show answer'}>
          <button
            ref={eyeRef}
            type="button"
            aria-label={quickOpen ? 'Hide answer' : 'Show answer'}
            aria-expanded={quickOpen}
            aria-controls={panelId}
            onClick={() => onQuickToggle(!quickOpen)}
            className={cn(
              icon,
              quickOpen
                ? 'text-brand hover:bg-brand-soft'
                : 'text-icon-muted hover:bg-tab hover:text-ink-strong',
            )}
          >
            {quickOpen ? (
              <EyeOff className="size-4" strokeWidth={1.75} />
            ) : (
              <Eye className="size-4" strokeWidth={1.75} />
            )}
          </button>
        </Tooltip>
        <Tooltip label={starred ? 'Unstar' : 'Star'}>
          <button
            type="button"
            aria-pressed={starred}
            aria-label={starred ? 'Unstar question' : 'Star question'}
            onClick={(e) => {
              if (!starred) popStar(e.currentTarget)
              toggleStar(x.id)
            }}
            className={cn(
              icon,
              starred
                ? 'text-ink-strong hover:bg-tab'
                : 'text-icon-muted hover:bg-tab hover:text-ink-strong',
            )}
          >
            <Star className="star-fill size-4" strokeWidth={1.75} />
          </button>
        </Tooltip>
        <ChevronRight
          aria-hidden="true"
          className="question-row-open size-4 shrink-0 text-icon-muted"
          strokeWidth={1.75}
        />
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
          <div className="question-row-answer mr-3 mb-6 ml-[87px] max-w-[60ch] pt-3">
            <p className="mb-2 text-[12px] font-medium text-muted">Ideal answer</p>
            <AnswerText text={x.a} className="text-[15px] leading-relaxed text-ink" />
          </div>
        </div>
      </div>
    </li>
  )
}
