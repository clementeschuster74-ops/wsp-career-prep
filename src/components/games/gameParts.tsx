import { ChevronLeft } from 'lucide-react'
import { useEffect, useRef } from 'react'
import { primaryButton, quietButton, secondaryButton } from '@/components/shared/buttons'
import { navigate } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { cn } from '@/lib/utils'
import { longDate } from './gameText'

// The pieces both daily games share: the page heading and the end screen's actions.

// A game's heading, focused when its screen opens so keyboard and screen reader users land on it.
export function GameHeading({ title, day }: { title: string; day: string }) {
  const ref = useRef<HTMLHeadingElement>(null)
  useEffect(() => ref.current?.focus({ preventScroll: true }), [])
  return (
    <div className="mt-2">
      <h2
        ref={ref}
        tabIndex={-1}
        className="text-[18px] font-semibold tracking-[-0.015em] text-ink-strong outline-none"
      >
        {title}
      </h2>
      <p className="mt-0.5 text-[13px] text-card-body">{longDate(day)}</p>
    </div>
  )
}

export function BackToWeek({ onBack }: { onBack: () => void }) {
  return (
    <button type="button" onClick={onBack} className={cn(quietButton, 'mb-1 -ml-2.5 pr-3 pl-1.5')}>
      <ChevronLeft className="size-4" strokeWidth={2} aria-hidden="true" />
      Brain Teasers
    </button>
  )
}

// What follows a finished game: how it went, and the two places to go from here.
export function Finished({ line, onBack }: { line: string; onBack: () => void }) {
  return (
    <section aria-label="Result" className="mt-8 border-t border-card-border pt-5">
      <p role="status" className="text-[15px] font-semibold text-ink-strong">
        {line}
      </p>
      <p className="mt-0.5 text-[13px] text-card-body">A new one every day.</p>
      <div className="mt-4 flex flex-wrap gap-2">
        <button type="button" onClick={onBack} className={primaryButton}>
          Back to Brain Teasers
        </button>
        <button
          type="button"
          onClick={() => navigate(PAGE_PATH['question-bank'])}
          className={secondaryButton}
        >
          Drill questions
        </button>
      </div>
    </section>
  )
}
