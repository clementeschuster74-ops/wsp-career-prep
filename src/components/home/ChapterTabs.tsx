import { CHAPTERS, type Chapter } from '@/data/curriculum'
import { cn, rovingTabs } from '@/lib/utils'

// Topic chips, one per topic: the selected one is highlighted in the brand green. They wrap onto
// another row when they don't fit; phones get a select instead.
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
  // The selected tab is the one Tab stop (the first when none is).
  const noneSelected = !(value === null ? all : order.includes(value))
  const tab = (key: string, selected: boolean, onClick: () => void, label: string, n?: number) => (
    <button
      key={key}
      type="button"
      role="tab"
      aria-selected={selected}
      tabIndex={selected || (noneSelected && key === order[0]) ? 0 : -1}
      onClick={onClick}
      className={cn(
        'touch-target flex min-h-[34px] items-center gap-1.5 rounded-[7px] border px-3 text-[12px] whitespace-nowrap transition-colors',
        selected
          ? 'border-brand bg-brand-soft font-medium text-brand'
          : 'border-transparent bg-row text-card-body hover:bg-tab hover:text-ink-strong',
        n === 0 && !selected && 'opacity-60 hover:opacity-100 focus-visible:opacity-100',
      )}
    >
      {label}
      {n !== undefined && (
        <span className={cn('tabular-nums', selected ? 'text-brand' : 'text-muted')}>{n}</span>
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
        role="tablist"
        aria-label="Topic"
        {...rovingTabs}
        className="flex flex-wrap gap-2 max-[900px]:pointer-fine:gap-y-2.5"
      >
        {order.map((c) => tab(c, value === c, () => onChange(c), c, count?.(c)))}
        {all && tab('all', value === null, all.onSelect, all.label, all.count)}
      </div>
    </>
  )
}
