import { CHAPTER_SHORT, CHAPTERS, type Chapter } from '@/data/curriculum'
import { SegmentTabs } from '@/components/shared/SegmentTabs'
import { segmentTab } from '@/components/shared/segmented'
import { cn } from '@/lib/utils'

// The topics as one segmented row: each by its short name (the full one on hover) with how many
// questions it has, the selected one raised on the track. It stays one line: when the row is wider
// than the page it slides, with an arrow at the end that has more; phones get a select instead.
// `order` puts the tabs in another order (e.g. by role). `all` adds a first tab for every topic,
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
  // The selected tab is the one Tab stop (the first when none is).
  const noneSelected = !(value === null ? all : order.includes(value))
  const first = all ? 'all' : order[0]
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
      tabIndex={selected || (noneSelected && key === first) ? 0 : -1}
      title={full === label ? undefined : full}
      aria-label={full === label ? undefined : `${full}${n === undefined ? '' : `, ${n}`}`}
      onClick={onClick}
      className={segmentTab(selected, n === 0)}
    >
      {label}
      {n !== undefined && (
        <span className={cn('text-[13px] tabular-nums', selected ? 'text-brand' : 'text-muted')}>
          {n}
        </span>
      )}
    </button>
  )
  return (
    <>
      <label className="mobile-topic-picker">
        <span className="sr-only">Topic</span>
        <select
          value={value ?? '__all__'}
          onChange={(event) =>
            event.target.value === '__all__'
              ? all?.onSelect()
              : onChange(event.target.value as Chapter)
          }
        >
          {all && (
            <option value="__all__">
              {all.label}
              {all.count !== undefined ? ` (${all.count})` : ''}
            </option>
          )}
          {order.map((chapter) => (
            <option key={chapter} value={chapter}>
              {chapter}
              {count ? ` (${count(chapter)})` : ''}
            </option>
          ))}
        </select>
      </label>
      <SegmentTabs label="Topic" selected={value} square>
        {all && tab('all', value === null, all.onSelect, all.label, all.label, all.count)}
        {order.map((c) => tab(c, value === c, () => onChange(c), CHAPTER_SHORT[c], c, count?.(c)))}
      </SegmentTabs>
    </>
  )
}
