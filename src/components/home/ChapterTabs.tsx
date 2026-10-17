import { useEffect, useRef, useState, type CSSProperties } from 'react'
import { CHAPTER_SHORT, CHAPTERS, type Chapter } from '@/data/curriculum'
import { cn, rovingTabs } from '@/lib/utils'

// The topics as one segmented row: each by its short name (the full one on hover) with how many
// questions it has, the selected one raised on the track. It stays one line: when the row is wider
// than the page it scrolls sideways, fading at the edge that has more; phones get a select instead.
// `order` puts the tabs in another order (e.g. by role). `all` adds a last tab for every topic,
// selected when `value` is null. `count` puts a number beside each topic's name; a topic with none
// fades but stays clickable.
export function ChapterTabs({
  value,
  onChange,
  order = CHAPTERS,
  all,
  count,
}: {
  value: Chapter | null
  onChange: (c: Chapter) => void
  order?: readonly Chapter[]
  all?: { label: string; count?: number; onSelect: () => void }
  count?: (c: Chapter) => number
}) {
  const track = useRef<HTMLDivElement>(null)
  const [more, setMore] = useState({ left: false, right: false })
  // Which edges have more to scroll to, for their fades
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
  // The selected topic stays in view
  useEffect(() => {
    track.current
      ?.querySelector<HTMLElement>('[aria-selected="true"]')
      ?.scrollIntoView?.({ block: 'nearest', inline: 'nearest' })
  }, [value])

  // The selected tab is the one Tab stop (the first when none is).
  const noneSelected = !(value === null ? all : order.includes(value))
  const tab = (
    key: string,
    selected: boolean,
    onClick: () => void,
    label: string,
    full: string,
    n?: number,
  ) => (
    <button
      key={key}
      type="button"
      role="tab"
      aria-selected={selected}
      tabIndex={selected || (noneSelected && key === order[0]) ? 0 : -1}
      title={full === label ? undefined : full}
      onClick={onClick}
      className={cn(
        'flex min-h-9 shrink-0 items-center gap-1.5 rounded-lg px-3 text-[13px] whitespace-nowrap transition-[background-color,color,box-shadow] motion-reduce:transition-none',
        selected
          ? 'bg-surface font-medium text-ink-strong shadow-sm ring-1 ring-card-border'
          : 'text-card-body hover:bg-surface/60 hover:text-ink-strong',
        n === 0 && !selected && 'opacity-60 hover:opacity-100 focus-visible:opacity-100',
      )}
    >
      {label}
      {n !== undefined && (
        <span className={cn('text-[12px] tabular-nums', selected ? 'text-brand' : 'text-muted')}>
          {n}
        </span>
      )}
    </button>
  )
  const fade = (side: 'left' | 'right') => (more[side] ? 'transparent 0, #000 28px' : '#000 0')
  const mask = `linear-gradient(to right, ${fade('left')}, #000 calc(100% - 28px), ${
    more.right ? 'transparent 100%' : '#000 100%'
  })`
  return (
    <>
      <label className="mobile-topic-picker">
        Topic
        <select
          value={value ?? '__all__'}
          onChange={(event) =>
            event.target.value === '__all__'
              ? all?.onSelect()
              : onChange(event.target.value as Chapter)
          }
        >
          {order.map((chapter) => (
            <option key={chapter} value={chapter}>
              {chapter}
              {count ? ` (${count(chapter)})` : ''}
            </option>
          ))}
          {all && (
            <option value="__all__">
              {all.label}
              {all.count !== undefined ? ` (${all.count})` : ''}
            </option>
          )}
        </select>
      </label>
      <div
        ref={track}
        role="tablist"
        aria-label="Topic"
        {...rovingTabs}
        className="flex w-fit max-w-full gap-0.5 overflow-x-auto rounded-xl border border-card-border bg-row p-1"
        style={
          {
            scrollbarWidth: 'none',
            maskImage: mask,
            WebkitMaskImage: mask,
          } as CSSProperties
        }
      >
        {order.map((c) => tab(c, value === c, () => onChange(c), CHAPTER_SHORT[c], c, count?.(c)))}
        {all && tab('all', value === null, all.onSelect, all.label, all.label, all.count)}
      </div>
    </>
  )
}
