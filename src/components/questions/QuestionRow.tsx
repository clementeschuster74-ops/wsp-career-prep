import { ChevronRight, Eye, EyeOff, Star } from 'lucide-react'
import { useId, useRef, type MouseEvent } from 'react'
import { toggleStar } from '@/data/progress'
import { numberOf, type Question } from '@/data/questions'
import type { ListTier } from '@/data/questionMeta'
import { cn } from '@/lib/utils'
import { QuestionMeta, Tooltip } from './MetaIcons'
import { AnswerText } from './AnswerText'

// The question and eye reveal the same inline answer; only the arrow leaves the list.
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
  const questionRef = useRef<HTMLButtonElement>(null)
  const buttonRef = useRef<HTMLButtonElement>(null)
  const toggleAnswer = (event: MouseEvent<HTMLButtonElement>) => {
    buttonRef.current = event.currentTarget
    onQuickToggle(!quickOpen)
  }
  const closeAnswer = () => {
    onQuickToggle(false)
    ;(buttonRef.current ?? questionRef.current)?.focus()
  }

  return (
    <li
      className="relative"
      onKeyDown={(event) => {
        if (quickOpen && event.key === 'Escape') {
          event.stopPropagation()
          closeAnswer()
        }
      }}
    >
      <div
        className={cn(
          'question-row-main flex items-center gap-1 px-3 transition-colors hover:bg-row',
          quickOpen && 'bg-tab',
        )}
      >
        <button
          ref={questionRef}
          type="button"
          aria-expanded={quickOpen}
          aria-controls={panelId}
          onClick={toggleAnswer}
          className="question-row-summary mr-2 flex min-w-0 flex-1 items-start gap-3 py-5 text-left"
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
            type="button"
            aria-label="Quick view"
            aria-expanded={quickOpen}
            aria-controls={panelId}
            onClick={toggleAnswer}
            className={cn(
              'flex size-8 shrink-0 items-center justify-center rounded-md transition-colors',
              quickOpen
                ? 'text-brand hover:bg-brand-soft'
                : 'text-icon-muted hover:bg-row hover:text-ink-strong',
            )}
          >
            {quickOpen ? (
              <EyeOff className="size-4" strokeWidth={1.75} />
            ) : (
              <Eye className="size-4" strokeWidth={1.75} />
            )}
          </button>
        </Tooltip>
        <button
          type="button"
          aria-pressed={starred}
          aria-label={starred ? 'Unstar question' : 'Star question'}
          title={starred ? 'Unstar' : 'Star'}
          onClick={() => toggleStar(x.id)}
          className={cn(
            'flex size-8 shrink-0 items-center justify-center rounded-md transition-colors',
            starred ? 'text-level-medium' : 'text-icon-faint hover:text-ink-strong',
          )}
        >
          <Star className={cn('size-4', starred && 'fill-current')} strokeWidth={1.75} />
        </button>
        <button
          type="button"
          aria-label={`Open question ${numberOf(x)}`}
          title="Open question"
          onClick={onOpen}
          className="flex size-8 shrink-0 items-center justify-center rounded-md text-icon-muted transition-colors hover:bg-row hover:text-ink-strong"
        >
          <ChevronRight aria-hidden="true" className="size-4" strokeWidth={2} />
        </button>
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
          <div className="question-row-answer mr-3 mb-6 ml-[87px] max-w-[75ch] pt-3">
            <div className="mb-2 flex items-center justify-between gap-3">
              <span className="text-[12px] font-medium text-muted">Ideal answer</span>
              <button
                type="button"
                onClick={closeAnswer}
                className="rounded-md px-2 py-1 text-[12px] text-muted hover:bg-row hover:text-ink-strong"
              >
                Hide answer
              </button>
            </div>
            <AnswerText text={x.a} className="text-[15px] leading-relaxed text-ink" />
          </div>
        </div>
      </div>
    </li>
  )
}
