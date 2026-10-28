import { useEffect, useRef, useState, type CSSProperties } from 'react'
import { cn } from '@/lib/utils'

// The app's segmented control (topics, the command center's range): round tabs on a round soft
// track, the selected one raised on it by a pill that slides between them (.segment-slider, drawn
// by SegmentTabs, its own file, which wires the track as a tablist that scrolls sideways).
export const segmentTrack =
  'flex w-fit max-w-full min-w-0 overflow-x-auto rounded-full border border-card-border bg-row p-1'

export const segmentTab = (selected: boolean, quiet?: boolean) =>
  cn(
    'flex min-h-9 shrink-0 items-center gap-1.5 rounded-full px-3.5 text-[13px] whitespace-nowrap transition-colors motion-reduce:transition-none',
    selected
      ? 'font-medium text-ink-strong'
      : cn(quiet ? 'text-muted' : 'text-card-body', 'hover:text-ink-strong'),
  )

// A track wider than its space scrolls sideways (no scrollbar); `more` says which edges have more
// past them, and `fade` fades those edges, so nothing is cut at a hard line. The selected tab
// stays in view as `selected` changes.
export function useSegmentFade(selected: unknown) {
  const track = useRef<HTMLDivElement>(null)
  const [more, setMore] = useState({ left: false, right: false })
  useEffect(() => {
    const el = track.current
    if (!el) return
    const update = () =>
      setMore({
        left: el.scrollLeft > 1,
        right: el.scrollLeft + el.clientWidth < el.scrollWidth - 1,
      })
    update()
    const observer = new ResizeObserver(update)
    observer.observe(el)
    el.addEventListener('scroll', update, { passive: true })
    return () => {
      observer.disconnect()
      el.removeEventListener('scroll', update)
    }
  }, [])
  useEffect(() => {
    track.current
      ?.querySelector<HTMLElement>('[aria-selected="true"]')
      ?.scrollIntoView?.({ block: 'nearest', inline: 'nearest' })
  }, [selected])
  const mask = `linear-gradient(to right, ${more.left ? 'transparent 0, #000 28px' : '#000 0'}, #000 calc(100% - 28px), ${more.right ? 'transparent 100%' : '#000 100%'})`
  const fade: CSSProperties = { scrollbarWidth: 'none', maskImage: mask, WebkitMaskImage: mask }
  return { track, more, fade }
}
