import { useLayoutEffect, useRef, useState } from 'react'
import { cn } from '@/lib/utils'

// The tracker's column headings, pinned to the top of the window while the page scrolls. The table
// scrolls sideways inside its own frame, and a frame that scrolls stops its header sticking to the
// window, so this is a copy laid over the real header: it takes the real cells' widths and follows
// the frame's sideways scroll, its first cell pinned like the table's. Screen readers use the real
// header, so the copy is hidden from them.
export function PinnedHeader({
  frame,
  labels,
}: {
  frame: HTMLDivElement | null
  labels: readonly string[]
}) {
  const copy = useRef<HTMLDivElement>(null)
  const [widths, setWidths] = useState<number[]>([])
  const key = labels.join('|')

  useLayoutEffect(() => {
    const el = frame
    if (!el) return
    const cells = [...el.querySelectorAll('thead th')]
    const follow = () => {
      if (copy.current) copy.current.scrollLeft = el.scrollLeft
    }
    const measure = () => {
      setWidths(cells.map((th) => th.getBoundingClientRect().width))
      follow()
    }
    // Measured before the first paint, then again whenever a column or the frame resizes.
    measure()
    const observer = new ResizeObserver(measure)
    observer.observe(el)
    cells.forEach((th) => observer.observe(th))
    el.addEventListener('scroll', follow, { passive: true })
    return () => {
      observer.disconnect()
      el.removeEventListener('scroll', follow)
    }
  }, [frame, key])

  return (
    <div
      ref={copy}
      aria-hidden="true"
      // Phones have the app's menu bar at the top, so it pins under that.
      className="sticky top-0 z-30 mx-px -mb-8 h-8 overflow-hidden rounded-t-lg bg-grid-head max-[900px]:top-[calc(52px+env(safe-area-inset-top))]"
    >
      <div className="flex h-8 w-max">
        {labels.map((label, i) => (
          <div
            key={label}
            style={{ width: widths[i] }}
            className={cn(
              'flex shrink-0 items-center justify-center px-2.5 text-[14px] font-semibold whitespace-nowrap text-on-grid',
              i === 0 && 'sticky left-0 z-10 bg-grid-head',
              i <= 1 && 'justify-start',
            )}
          >
            {label}
          </div>
        ))}
      </div>
    </div>
  )
}
