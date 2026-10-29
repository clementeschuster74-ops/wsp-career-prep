import { ChevronLeft, ChevronRight } from 'lucide-react'
import type { ReactNode } from 'react'
import { segmentTrack, useSegmentFade } from '@/components/shared/segmented'
import { useIndicator } from '@/lib/motion'
import { cn, rovingTabs } from '@/lib/utils'

// Segmented tabs that slide: the selected tab is raised by a pill that moves between them. When
// they don't all fit, the row scrolls sideways, its edges fade where there's more, and a round
// arrow sits outside each end (dimmed at the end reached) to slide it by most of its width. Swipe,
// the trackpad and the arrow keys (rovingTabs, which scroll the focused tab into view) work too,
// so the arrows are for the pointer only. `wrap` instead lays them out as squared tabs over as many
// lines as they need, every one in view and a click away (the Questions topics).
export function SegmentTabs({
  label,
  selected,
  wrap,
  children,
}: {
  label: string
  selected: unknown
  wrap?: boolean
  children: ReactNode
}) {
  const { track, more, fade } = useSegmentFade(selected)
  const pill = useIndicator<HTMLDivElement>(selected)
  const overflow = !wrap && (more.left || more.right)
  const slide = (by: -1 | 1) => {
    const el = track.current
    if (!el) return
    const still = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches
    el.scrollBy({ left: by * (el.clientWidth - 112), behavior: still ? 'auto' : 'smooth' })
  }
  return (
    <div className="flex max-w-full items-center gap-1.5">
      {overflow && <SlideArrow side="left" off={!more.left} onClick={() => slide(-1)} />}
      <div
        ref={track}
        className={
          wrap
            ? 'flex max-w-full min-w-0 rounded-xl border border-card-border bg-row p-1'
            : segmentTrack
        }
        style={wrap ? undefined : fade}
      >
        {/* The tabs on their own row inside the scrolling track, so the pill scrolls with them */}
        <div
          ref={pill}
          role="tablist"
          aria-label={label}
          {...rovingTabs}
          className={cn(
            'segment-slider slide-indicator flex gap-0.5',
            wrap && 'segment-square flex-wrap',
          )}
        >
          {children}
        </div>
      </div>
      {overflow && <SlideArrow side="right" off={!more.right} onClick={() => slide(1)} />}
    </div>
  )
}

function SlideArrow({
  side,
  off,
  onClick,
}: {
  side: 'left' | 'right'
  off: boolean
  onClick: () => void
}) {
  const Icon = side === 'left' ? ChevronLeft : ChevronRight
  return (
    <button
      type="button"
      tabIndex={-1}
      aria-hidden="true"
      disabled={off}
      onClick={onClick}
      className="flex size-9 shrink-0 items-center justify-center rounded-full text-card-body transition-[color,background-color,opacity] hover:bg-row hover:text-ink-strong disabled:pointer-events-none disabled:opacity-30"
    >
      <Icon className="size-4.5" strokeWidth={2} />
    </button>
  )
}
