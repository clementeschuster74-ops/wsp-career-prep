import { CHAPTERS, type Chapter } from '@/data/curriculum'
import { cn } from '@/lib/utils'

// Pill tabs, one per topic: the selected one sits on a light gray pill. They wrap onto a second
// row when they don't fit.
// `order` puts the tabs in another order (e.g. by role). `all` adds a last tab for every topic,
// selected when `value` is null. `count` puts a number beside each topic's name.
export function ChapterTabs({
  value,
  onChange,
  order = CHAPTERS,
  size = 'large',
  all,
  count,
}: {
  value: Chapter | null
  onChange: (c: Chapter) => void
  order?: readonly Chapter[]
  // Small bordered pills where another row of tabs leads (Study Sessions' filters).
  size?: 'large' | 'small'
  all?: { label: string; count?: number; onSelect: () => void }
  count?: (c: Chapter) => number
}) {
  const tab = (key: string, selected: boolean, onClick: () => void, label: string, n?: number) => (
    <button
      key={key}
      type="button"
      role="tab"
      aria-selected={selected}
      onClick={onClick}
      className={cn(
        'flex items-center gap-1.5 whitespace-nowrap transition-colors',
        size === 'small'
          ? cn(
              'h-[31px] rounded-lg border px-3 text-[12.5px]',
              selected
                ? 'border-ink-strong bg-ink-strong text-on-ink'
                : 'border-card-border-hover text-ink hover:bg-row',
            )
          : cn(
              'h-9 rounded-full px-[17px] text-[14px]',
              selected ? 'bg-tab text-ink-strong' : 'text-track-inactive hover:text-ink-strong',
            ),
      )}
    >
      {label}
      {n !== undefined && <span className="tabular-nums opacity-60">{n}</span>}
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
        className={cn('flex flex-wrap', size === 'small' ? 'gap-1.5' : 'gap-y-1')}
      >
        {order.map((c) => tab(c, value === c, () => onChange(c), c, count?.(c)))}
        {all && tab('all', value === null, all.onSelect, all.label, all.count)}
      </div>
    </>
  )
}
