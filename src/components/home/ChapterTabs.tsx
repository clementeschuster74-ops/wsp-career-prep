import { CHAPTER_SHORT, CHAPTERS, type Chapter } from '@/data/curriculum'
import { segmentTab, segmentTrack, useSegmentFade } from '@/components/shared/segmented'
import { cn, rovingTabs } from '@/lib/utils'

// The topics as one segmented row: each by its short name (the full one on hover) with how many
// questions it has, the selected one raised on the track. It stays one line: when the row is wider
// than the page it scrolls sideways, fading at the edge that has more; phones get a select instead.
// `order` puts the tabs in another order (e.g. by role). `all` adds a last tab for every topic,
// selected when `value` is null. `count` puts a number beside each topic's name; a topic with none
// is muted but stays clickable.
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
  const { track, fade } = useSegmentFade(value)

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
      aria-label={full === label ? undefined : `${full}${n === undefined ? '' : `, ${n}`}`}
      onClick={onClick}
      className={segmentTab(selected, n === 0)}
    >
      {label}
      {n !== undefined && (
        <span className={cn('text-[12px] tabular-nums', selected ? 'text-brand' : 'text-muted')}>
          {n}
        </span>
      )}
    </button>
  )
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
        className={segmentTrack}
        style={fade}
      >
        {order.map((c) => tab(c, value === c, () => onChange(c), CHAPTER_SHORT[c], c, count?.(c)))}
        {all && tab('all', value === null, all.onSelect, all.label, all.label, all.count)}
      </div>
    </>
  )
}
