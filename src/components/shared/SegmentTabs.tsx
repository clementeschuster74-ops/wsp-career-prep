import { ChevronLeft, ChevronRight } from 'lucide-react'
import type { ReactNode } from 'react'
import { segmentTrack, useSegmentFade } from '@/components/shared/segmented'
import { cn, rovingTabs } from '@/lib/utils'

// Segmented tabs that slide: when they don't all fit, a round arrow at each end with more past it
// slides the row by most of its width, over a fade into the track, so the tab under it reads as
// "more this way" rather than cut off. Swipe, the trackpad and the arrow keys (rovingTabs, which
// scroll the focused tab into view) work too, so the arrows are for the pointer only.
export function SegmentTabs({
  label,
  selected,
  children,
}: {
  label: string
  selected: unknown
  children: ReactNode
}) {
  const { track, more } = useSegmentFade(selected)
  const slide = (by: -1 | 1) => {
    const el = track.current
    if (!el) return
    const still = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches
    el.scrollBy({ left: by * (el.clientWidth - 112), behavior: still ? 'auto' : 'smooth' })
  }
  return (
    <div className="relative w-fit max-w-full">
      <div
        ref={track}
        role="tablist"
        aria-label={label}
        {...rovingTabs}
        className={segmentTrack}
        style={{ scrollbarWidth: 'none' }}
      >
        {children}
      </div>
      {more.left && <SlideArrow side="left" onClick={() => slide(-1)} />}
      {more.right && <SlideArrow side="right" onClick={() => slide(1)} />}
    </div>
  )
}

function SlideArrow({ side, onClick }: { side: 'left' | 'right'; onClick: () => void }) {
  const Icon = side === 'left' ? ChevronLeft : ChevronRight
  return (
    <button
      type="button"
      tabIndex={-1}
      aria-hidden="true"
      onClick={onClick}
      className={cn(
        'group absolute inset-y-px flex w-16 items-center from-row from-55% to-transparent',
        side === 'left'
          ? 'left-px justify-start rounded-l-[11px] bg-linear-to-r pl-1.5'
          : 'right-px justify-end rounded-r-[11px] bg-linear-to-l pr-1.5',
      )}
    >
      <span className="flex size-8 items-center justify-center rounded-full bg-surface text-card-body shadow-sm ring-1 ring-card-border transition-colors group-hover:text-ink-strong group-hover:ring-card-border-hover">
        <Icon className="size-4" strokeWidth={2} />
      </span>
    </button>
  )
}
