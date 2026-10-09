import { ChevronRight } from 'lucide-react'
import { useId } from 'react'
import { cn } from '@/lib/utils'
import { CoachMark } from '../shared/CoachMark'

// The one way into the Coach from a question: a card in the column beside the card from 1024px, a
// full-width row under it below that. The page places it; the layout follows the breakpoint.
export function CoachCompanion({
  onOpen,
  open,
  controls,
  className,
}: {
  onOpen: () => void
  open: boolean
  // The panel's id, named while it's open
  controls?: string
  className?: string
}) {
  const id = useId()
  return (
    <button
      type="button"
      aria-haspopup="dialog"
      aria-expanded={open}
      aria-controls={open ? controls : undefined}
      aria-labelledby={`${id}-t`}
      aria-describedby={`${id}-d`}
      data-open={open || undefined}
      onClick={onOpen}
      className={cn('ask-coach', className)}
    >
      <span className="ask-coach-tile">
        <CoachMark />
      </span>
      <span className="ask-coach-text">
        <span id={`${id}-t`} className="ask-coach-title">
          Ask Coach about this question
        </span>
        <span id={`${id}-d`} className="ask-coach-detail">
          <span className="sm:hidden">Answer typed or out loud, get a score.</span>
          <span className="max-sm:hidden">
            Answer it typed or out loud, and get a score with feedback.
          </span>
        </span>
      </span>
      <ChevronRight className="ask-coach-chevron" strokeWidth={2} aria-hidden="true" />
    </button>
  )
}
