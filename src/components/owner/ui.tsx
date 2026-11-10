import { useState, type KeyboardEvent, type ReactNode } from 'react'
import { SegmentTabs } from '@/components/shared/SegmentTabs'
import { segmentTab } from '@/components/shared/segmented'
import type { QuestionInfo } from '@/data/questionMeta'
import { navigate } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { cn } from '@/lib/utils'
import { BANDS, day, duration, type Audience, type Band, type Summary, type Week } from './data'
import { changeText, hourName, localHours, localZone, weekName, WEEKDAYS } from './insights'

// The command center's parts: stats in a hairline grid, charts in one hue (the chart step of Meter
// Cyan) with a readout above each that follows the pointer or the arrow keys, drill bands in the
// score-dot colors with a legend, and plain tables that drop secondary columns on phones.

// A rate or average passes its n, shown after the label.
export function Stat({ label, value, n }: { label: string; value: string; n?: number }) {
  return (
    <div className="flex min-w-0 flex-col-reverse justify-end gap-1 bg-surface px-4 py-3.5">
      <dt className="text-[13px] leading-snug text-muted">
        {label}
        {!!n && <span className="whitespace-nowrap"> · n = {n.toLocaleString()}</span>}
      </dt>
      <dd className="text-[22px] leading-tight font-semibold tracking-[-0.02em] text-ink-strong tabular-nums">
        {value}
      </dd>
    </div>
  )
}

export function Stats({ children }: { children: ReactNode }) {
  return (
    <dl className="mt-7 grid grid-cols-2 gap-px overflow-hidden rounded-card border border-card-border bg-card-border sm:grid-cols-5 max-sm:[&>:last-child:nth-child(odd)]:col-span-2">
      {children}
    </dl>
  )
}

export function Card({
  title,
  aside,
  children,
  className,
}: {
  title: string
  aside?: ReactNode
  children: ReactNode
  className?: string
}) {
  return (
    <section
      className={cn(
        'min-w-0 rounded-card border border-card-border bg-surface p-4 sm:p-5',
        className,
      )}
    >
      <div className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1">
        <h2 className="text-[15px] font-semibold text-ink-strong">{title}</h2>
        {aside}
      </div>
      <div className="mt-3">{children}</div>
    </section>
  )
}

export function Section({
  title,
  aside,
  children,
}: {
  title: string
  aside?: ReactNode
  children: ReactNode
}) {
  return (
    <section className="mt-10">
      <div className="flex flex-wrap items-center justify-between gap-x-6 gap-y-2">
        <h2 className="text-[17px] font-semibold text-ink-strong">{title}</h2>
        {aside}
      </div>
      <div className="mt-3">{children}</div>
    </section>
  )
}

export function Notice({ children }: { children: ReactNode }) {
  return <p className="mt-10 max-w-[62ch] text-[14.5px] leading-relaxed text-ink">{children}</p>
}

export function Empty({ children }: { children: ReactNode }) {
  return <p className="py-3 text-[13.5px] text-muted">{children}</p>
}

// A small segmented choice (a range, a sort), the app's own control.
export function Choice<T extends string | number>({
  label,
  options,
  value,
  onChange,
}: {
  label: string
  options: { value: T; label: string }[]
  value: T
  onChange: (value: T) => void
}) {
  // Wider than its space, it slides, never cutting a tab off.
  return (
    <SegmentTabs label={label} selected={value}>
      {options.map((o) => (
        <button
          key={o.value}
          type="button"
          role="tab"
          aria-selected={value === o.value}
          tabIndex={value === o.value ? 0 : -1}
          onClick={() => onChange(o.value)}
          className={segmentTab(value === o.value)}
        >
          {o.label}
        </button>
      ))}
    </SegmentTabs>
  )
}

// One readout for a chart: the pointer or the arrow keys pick a mark; leaving puts it back.
function useReadout(count: number, start: number) {
  const [at, setAt] = useState<number | null>(null)
  const onKeyDown = (e: KeyboardEvent, row = 1) => {
    const moves: Record<string, number> = {
      ArrowLeft: -1,
      ArrowRight: 1,
      ArrowUp: -row,
      ArrowDown: row,
    }
    if (e.key === 'Home' || e.key === 'End') setAt(e.key === 'Home' ? 0 : count - 1)
    else if (moves[e.key] && (row > 1 || (e.key !== 'ArrowUp' && e.key !== 'ArrowDown')))
      setAt((i) => Math.min(count - 1, Math.max(0, (i ?? start) + moves[e.key])))
    else return
    e.preventDefault()
  }
  return { at, setAt, onKeyDown, clear: () => setAt(null) }
}

// Days as columns from one baseline.
export function Columns({
  label,
  data,
  format,
}: {
  label: string
  data: { day: string; value: number }[]
  format: (n: number) => string
}) {
  const { at, setAt, onKeyDown, clear } = useReadout(data.length, data.length - 1)
  const max = Math.max(...data.map((d) => d.value))
  const shown = data[at ?? data.length - 1]
  return (
    <figure>
      <p className="text-[14px] text-muted">
        {day(shown.day)} ·{' '}
        <span className="font-semibold text-ink-strong">{format(shown.value)}</span>
      </p>
      <div className="mt-2 text-[13px] text-muted tabular-nums">{max ? format(max) : ''}</div>
      <div
        role="img"
        tabIndex={0}
        aria-label={`${label} by day; the arrow keys read each day above.`}
        onKeyDown={(e) => onKeyDown(e)}
        onPointerLeave={clear}
        onBlur={clear}
        className="flex h-32 items-end gap-0.5 border-y border-card-border"
      >
        {data.map((d, i) => (
          <div
            key={d.day}
            onPointerEnter={() => setAt(i)}
            className="flex h-full min-w-0 flex-1 items-end justify-center"
          >
            <div
              className={cn(
                'w-full max-w-6 rounded-t-[4px] bg-chart transition-opacity motion-reduce:transition-none',
                at !== null && at !== i && 'opacity-50',
              )}
              style={{ height: max ? `${(d.value / max) * 100}%` : 0 }}
            />
          </div>
        ))}
      </div>
      <div className="mt-1.5 flex justify-between text-[13px] text-muted">
        <span>{day(data[0].day)}</span>
        <span>{day(data[data.length - 1].day)}</span>
      </div>
      <table className="sr-only">
        <caption>{label} by day</caption>
        <tbody>
          {data.map((d) => (
            <tr key={d.day}>
              <th scope="row">{day(d.day)}</th>
              <td>{format(d.value)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </figure>
  )
}

// Students active by weekday and hour, in the owner's own time: one hue, light to dark; the readout
// above names each hour and its students and active time. Older servers send time only.
export function Heatmap({ cells }: { cells: Summary['hours'] }) {
  const zone = localZone()
  const { students, seconds } = localHours(cells, zone.offset)
  const byStudents = students.some(Boolean)
  const grid = byStudents ? students : seconds
  const max = Math.max(...grid)
  const busiest = grid
    .map((v, i) => ({ v, i }))
    .filter((c) => c.v)
    .sort((a, b) => b.v - a.v)
  const { at, setAt, onKeyDown, clear } = useReadout(grid.length, busiest[0]?.i ?? 0)
  const shown = at ?? busiest[0]?.i
  const name = (i: number) => `${WEEKDAYS[Math.floor(i / 24)]} ${hourName(i % 24)}`
  const people = (n: number) => `${n.toLocaleString()} ${n === 1 ? 'student' : 'students'}`
  const reading = (i: number) =>
    byStudents ? `${people(students[i])} · ${duration(seconds[i])}` : duration(seconds[i])
  return (
    <figure>
      <p className="text-[14px] text-muted">
        {shown === undefined ? (
          'No activity yet.'
        ) : (
          <>
            {name(shown)} · <span className="font-semibold text-ink-strong">{reading(shown)}</span>
          </>
        )}
      </p>
      <div
        role="img"
        tabIndex={0}
        aria-label={`${byStudents ? 'Students active' : 'Active time'} by weekday and hour, ${zone.name}. Busiest: ${
          busiest
            .slice(0, 3)
            .map((c) => `${name(c.i)} (${reading(c.i)})`)
            .join(', ') || 'none yet'
        }. The arrow keys read each hour above.`}
        onKeyDown={(e) => onKeyDown(e, 24)}
        onPointerLeave={clear}
        onBlur={clear}
        className="mt-3 grid grid-cols-[2.5rem_1fr] gap-x-2 gap-y-1"
      >
        {WEEKDAYS.map((w, d) => (
          <div key={w} className="contents">
            <span className="text-[13px] leading-7 text-muted">{w}</span>
            <div className="grid grid-cols-24 gap-[3px]">
              {grid.slice(d * 24, d * 24 + 24).map((v, h) => {
                const i = d * 24 + h
                return (
                  <div
                    key={h}
                    onPointerEnter={() => setAt(i)}
                    className={cn(
                      'h-7 rounded-[3px]',
                      v ? 'bg-chart' : 'bg-row',
                      at === i && 'ring-2 ring-ink-strong',
                    )}
                    style={v ? { opacity: Math.max(0.18, v / max) } : undefined}
                  />
                )
              })}
            </div>
          </div>
        ))}
        <span />
        <div className="mt-1 flex justify-between text-[13px] text-muted">
          <span>12 AM</span>
          <span>6 AM</span>
          <span>12 PM</span>
          <span>6 PM</span>
          <span>11 PM</span>
        </div>
      </div>
      <div
        aria-hidden="true"
        className="mt-4 flex items-center justify-end gap-1.5 text-[13px] text-muted"
      >
        Fewer
        {[0.18, 0.4, 0.6, 0.8, 1].map((o) => (
          <span key={o} className="size-4 rounded-[3px] bg-chart" style={{ opacity: o }} />
        ))}
        More
      </div>
    </figure>
  )
}

// The busiest hours of the week, most students first: when a reminder or a new feature lands best.
export function PeakHours({ cells }: { cells: Summary['hours'] }) {
  const { students, seconds } = localHours(cells, localZone().offset)
  const byStudents = students.some(Boolean)
  const grid = byStudents ? students : seconds
  const top = grid
    .map((v, i) => ({ v, i }))
    .filter((c) => c.v)
    .sort((a, b) => b.v - a.v || seconds[b.i] - seconds[a.i])
    .slice(0, 6)
  const days = WEEKDAYS.map((w, d) => ({
    w,
    v: grid.slice(d * 24, d * 24 + 24).reduce((a, b) => a + b, 0),
  })).sort((a, b) => b.v - a.v)
  if (!top.length) return <Empty>No activity yet.</Empty>
  return (
    <>
      <Bars
        rows={top.map((c) => ({
          key: String(c.i),
          label: `${WEEKDAYS[Math.floor(c.i / 24)]} ${hourName(c.i % 24)}`,
          value: c.v,
          text: byStudents
            ? `${c.v.toLocaleString()} ${c.v === 1 ? 'student' : 'students'}`
            : duration(c.v),
        }))}
      />
      <p className="mt-4 border-t border-card-border pt-3 text-[14px] text-ink">
        Busiest day <span className="font-semibold text-ink-strong">{days[0].w}</span>
      </p>
    </>
  )
}

// Growth: students each week as columns, those back from an earlier week under the new ones; the
// readout above follows the pointer or the arrow keys (the latest week by default).
export function WeekBars({ weeks }: { weeks: Week[] }) {
  const { at, setAt, onKeyDown, clear } = useReadout(weeks.length, weeks.length - 1)
  const max = Math.max(1, ...weeks.map((w) => w.students))
  const w = weeks[at ?? weeks.length - 1]
  return (
    <figure>
      <p className="text-[14px] text-muted">
        Week of {weekName(w.week)}
        {at === null || at === weeks.length - 1 ? ' (so far)' : ''} ·{' '}
        <span className="font-semibold text-ink-strong">
          {w.practicing.toLocaleString()} practicing
        </span>{' '}
        of {w.students.toLocaleString()} active · {w.new.toLocaleString()} new ·{' '}
        {w.drills.toLocaleString()} drills
      </p>
      <div
        role="img"
        tabIndex={0}
        aria-label="Students each week, new and returning; the arrow keys read each week above."
        onKeyDown={(e) => onKeyDown(e)}
        onPointerLeave={clear}
        onBlur={clear}
        className="mt-4 flex h-44 items-end gap-2 border-b border-card-border"
      >
        {weeks.map((x, i) => (
          <div
            key={x.week}
            onPointerEnter={() => setAt(i)}
            className={cn(
              'flex h-full min-w-0 flex-1 flex-col justify-end transition-opacity motion-reduce:transition-none',
              at !== null && at !== i && 'opacity-50',
            )}
          >
            <div
              className="trend-bar rounded-t-[4px] bg-chart/35"
              style={{ height: `${(x.new / max) * 100}%`, ['--i' as string]: i }}
            />
            <div
              className={cn('trend-bar bg-chart', !x.new && 'rounded-t-[4px]')}
              style={{ height: `${((x.students - x.new) / max) * 100}%`, ['--i' as string]: i }}
            />
          </div>
        ))}
      </div>
      <div className="mt-2 flex justify-between text-[13px] text-muted">
        <span>{weekName(weeks[0].week)}</span>
        <span>{weekName(weeks[weeks.length - 1].week)}</span>
      </div>
      <ul className="mt-3 flex flex-wrap gap-x-5 gap-y-1 text-[13px] text-muted">
        <li className="flex items-center gap-1.5">
          <span aria-hidden="true" className="size-2.5 rounded-sm bg-chart" />
          Returning
        </li>
        <li className="flex items-center gap-1.5">
          <span aria-hidden="true" className="size-2.5 rounded-sm bg-chart/35" />
          New
        </li>
      </ul>
      <table className="sr-only">
        <caption>Students each week</caption>
        <thead>
          <tr>
            <th scope="col">Week of</th>
            <th scope="col">Active</th>
            <th scope="col">Practicing</th>
            <th scope="col">New</th>
            <th scope="col">Drills</th>
          </tr>
        </thead>
        <tbody>
          {weeks.map((x) => (
            <tr key={x.week}>
              <th scope="row">{weekName(x.week)}</th>
              <td>{x.students}</td>
              <td>{x.practicing}</td>
              <td>{x.new}</td>
              <td>{x.drills}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </figure>
  )
}

// Who's around: active today, this week and this month, how often monthly students come back daily,
// and everyone ever seen split by when they were last seen, so a month-old visitor doesn't swell a
// rate meant for current students.
export function AudienceCard({ a }: { a: Audience }) {
  const parts = [
    { key: 'week', label: 'This week', value: a.seenWeek, color: 'bg-chart' },
    { key: 'month', label: 'Earlier this month', value: a.seenMonth, color: 'bg-chart/45' },
    { key: 'dormant', label: 'Away 30+ days', value: a.dormant, color: 'bg-ink/15' },
  ]
  const pct = (n: number) => (a.everyone ? Math.round((n / a.everyone) * 100) : 0)
  return (
    <>
      <dl className="grid grid-cols-3 gap-3">
        {[
          ['Today', a.today],
          ['7 days', a.week],
          ['30 days', a.month],
        ].map(([label, value]) => (
          <div key={label} className="flex flex-col-reverse">
            <dt className="text-[13px] text-muted">{label}</dt>
            <dd className="text-[26px] leading-tight font-semibold text-ink-strong tabular-nums">
              {Number(value).toLocaleString()}
            </dd>
          </div>
        ))}
      </dl>
      <p className="mt-4 text-[14px] text-ink">
        <span className="font-semibold text-ink-strong tabular-nums">
          {a.month ? Math.round((a.averageDaily / a.month) * 100) : 0}%
        </span>{' '}
        daily of monthly ·{' '}
        <span className="font-semibold text-ink-strong tabular-nums">{a.practicingWeek}</span>{' '}
        practiced this week
      </p>
      <div className="mt-5 border-t border-card-border pt-4">
        <p className="text-[14px] text-ink">
          Everyone, <span className="font-semibold text-ink-strong">{a.everyone}</span>, last seen
        </p>
        <div
          role="img"
          aria-label={parts.map((x) => `${x.label}: ${x.value} (${pct(x.value)}%)`).join(', ')}
          className="mt-2 flex h-3 gap-0.5 overflow-hidden rounded-[4px]"
        >
          {parts
            .filter((x) => x.value)
            .map((x) => (
              <div key={x.key} className={x.color} style={{ width: `${pct(x.value)}%` }} />
            ))}
        </div>
        <ul className="mt-3 space-y-1.5 text-[13px]">
          {parts.map((x) => (
            <li key={x.key} className="flex items-center gap-2">
              <span aria-hidden="true" className={cn('size-2.5 rounded-sm', x.color)} />
              <span className="text-ink">{x.label}</span>
              <span className="ml-auto text-muted tabular-nums">
                {x.value.toLocaleString()} · {pct(x.value)}%
              </span>
            </li>
          ))}
        </ul>
      </div>
    </>
  )
}

// Retention by first week: each cohort's size, then the share active each week after, shaded.
export function Retention({
  cohorts,
}: {
  cohorts: { week: string; students: number; active: number[] }[]
}) {
  const span = Math.max(...cohorts.map((c) => c.active.length))
  return (
    <div className="overflow-x-auto">
      <table className="w-full border-separate border-spacing-1 text-[13px] tabular-nums">
        <thead>
          <tr className="text-muted">
            <th scope="col" className="pr-2 text-left font-medium">
              First week
            </th>
            <th scope="col" className="pr-2 text-right font-medium">
              Students
            </th>
            {Array.from({ length: span }, (_, k) => (
              <th key={k} scope="col" className="min-w-11 text-center font-medium">
                {k ? `+${k}` : 'Wk 0'}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {cohorts.map((c) => (
            <tr key={c.week}>
              <th scope="row" className="pr-2 text-left font-normal whitespace-nowrap text-ink">
                {weekName(c.week)}
              </th>
              <td className="pr-2 text-right text-ink">{c.students}</td>
              {Array.from({ length: span }, (_, k) => {
                const n = c.active[k]
                const share = n === undefined || !c.students ? null : n / c.students
                return (
                  <td
                    key={k}
                    className={cn(
                      'h-9 rounded-[4px] text-center',
                      share === null ? '' : share >= 0.5 ? 'text-on-ink' : 'text-ink-strong',
                    )}
                    style={
                      share === null
                        ? undefined
                        : {
                            background: `color-mix(in oklab, var(--color-chart) ${Math.round(8 + share * 92)}%, var(--color-surface))`,
                          }
                    }
                  >
                    {share === null ? '' : `${Math.round(share * 100)}%`}
                  </td>
                )
              })}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}

// A headline figure with its change from the range before: green up, red down.
export function Kpi({
  label,
  value,
  pct,
  days,
}: {
  label: string
  value: string
  pct?: number | null
  days: number
}) {
  const text = changeText(pct ?? null)
  return (
    <div className="flex min-w-0 flex-col justify-between gap-2 bg-surface px-4 py-3.5">
      <dt className="text-[13px] leading-snug text-muted">{label}</dt>
      <dd className="flex flex-wrap items-baseline gap-x-2">
        <span className="text-[26px] leading-tight font-semibold tracking-[-0.02em] text-ink-strong tabular-nums">
          {value}
        </span>
        {text && (
          <span
            className={cn(
              'text-[13px] font-semibold tabular-nums',
              pct === Infinity || (pct ?? 0) > 0
                ? 'text-progress'
                : (pct ?? 0) < 0
                  ? 'text-weak'
                  : 'text-muted',
            )}
          >
            {text}
            <span className="sr-only"> from the previous {days} days</span>
          </span>
        )}
      </dd>
    </div>
  )
}

export function Bars({
  rows,
  max = Math.max(1, ...rows.map((r) => r.value)),
}: {
  rows: { key: string; label: ReactNode; value: number; text: string }[]
  max?: number
}) {
  return (
    <ul className="space-y-3">
      {rows.map((r) => (
        <li key={r.key}>
          <div className="flex items-baseline justify-between gap-3 text-[14px]">
            <span className="min-w-0 text-ink">{r.label}</span>
            <span className="shrink-0 text-muted tabular-nums">{r.text}</span>
          </div>
          <div
            aria-hidden="true"
            className="mt-1.5 h-2.5 rounded-r-[4px] bg-chart"
            style={{ width: `${(r.value / max) * 100}%` }}
          />
        </li>
      ))}
    </ul>
  )
}

// The three drill bands as one bar split by share, always with a legend (or, compact, a label).
export function BandBar({
  bands,
  label,
  compact,
  className,
}: {
  bands: Record<Band, number>
  label?: string
  compact?: boolean
  className?: string
}) {
  const total = BANDS.reduce((sum, b) => sum + bands[b.band], 0)
  if (!total) return compact ? <span className="text-muted">—</span> : null
  const legend = BANDS.map((b) => `${bands[b.band]} ${b.band}`).join(', ')
  return (
    <div
      className={cn('min-w-0', compact ? 'w-24' : 'w-full max-w-sm', className)}
      title={compact ? legend : undefined}
    >
      {label && <p className="mb-1.5 text-[13px] text-muted">{label}</p>}
      <div role="img" aria-label={legend} className="flex h-2.5 gap-0.5">
        {BANDS.filter((b) => bands[b.band]).map((b, i, shown) => (
          <div
            key={b.band}
            className={cn(
              b.color,
              i === 0 && 'rounded-l-[4px]',
              i === shown.length - 1 && 'rounded-r-[4px]',
            )}
            style={{ width: `${(bands[b.band] / total) * 100}%` }}
          />
        ))}
      </div>
      {!compact && (
        <ul className="mt-2 flex flex-wrap gap-x-4 gap-y-1 text-[13px] text-muted">
          {BANDS.map((b) => (
            <li key={b.band} className="flex items-center gap-1.5">
              <span aria-hidden="true" className={cn('size-2 rounded-full', b.color)} />
              {b.band}{' '}
              <span className="text-ink tabular-nums">{bands[b.band].toLocaleString()}</span>
            </li>
          ))}
        </ul>
      )}
    </div>
  )
}

// A band's dot and name, for one result.
export function BandLabel({ band }: { band: Band | null }) {
  if (!band) return <span className="text-muted">—</span>
  return (
    <span className="inline-flex items-center gap-1.5 whitespace-nowrap">
      <span
        aria-hidden="true"
        className={cn('size-2 rounded-full', BANDS.find((b) => b.band === band)!.color)}
      />
      {band}
    </span>
  )
}

// A plain table; on phones only the `narrow` columns stay, so nothing scrolls sideways.
export function Table({
  head,
  rows,
  narrow,
}: {
  head: string[]
  rows: { key: string; cells: ReactNode[] }[]
  narrow: number[]
}) {
  const hide = (i: number) => !narrow.includes(i) && 'max-sm:hidden'
  // A table wider than the page column scrolls inside its card, never the page; focusing a link
  // in it brings that cell into view.
  return (
    <div className="overflow-x-auto rounded-card border border-card-border bg-surface">
      <table className="w-full text-left text-[13.5px]">
        <thead>
          <tr className="border-b border-card-border text-[13px] text-muted">
            {head.map((h, i) => (
              <th
                key={h}
                scope="col"
                className={cn('px-4 py-2.5 font-medium max-sm:px-2.5', i && 'text-right', hide(i))}
              >
                {h}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map((r) => (
            <tr key={r.key} className="border-b border-card-border align-top last:border-0">
              {r.cells.map((c, i) => (
                <td
                  key={i}
                  className={cn(
                    'px-4 py-2.5 text-ink tabular-nums max-sm:px-2.5',
                    i ? 'text-right [&>div]:ml-auto' : '',
                    hide(i),
                  )}
                >
                  {c}
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}

// A table cell's rate or average with its n under it; a dash until there's a value.
export function Measured({ value, n, of }: { value: string | null; n: number; of?: number }) {
  if (value === null) return <span className="text-muted">—</span>
  return (
    <>
      {value}
      <span className="block text-[13px] whitespace-nowrap text-muted">
        n = {n.toLocaleString()}
        {of !== undefined && ` of ${of.toLocaleString()}`}
      </span>
    </>
  )
}

// A question's number (opening it) and, under it, its wording.
export function QuestionCell({ number, info }: { number: string; info?: QuestionInfo }) {
  return (
    <div className="max-w-[46ch] min-w-0">
      <a
        href={`${PAGE_PATH['question-bank']}/${number}`}
        onClick={(e) => {
          e.preventDefault()
          navigate(`${PAGE_PATH['question-bank']}/${number}`)
        }}
        className="font-medium text-brand hover:underline"
      >
        {number}
      </a>
      {info && <p className="mt-0.5 text-[13px] leading-snug text-muted">{info.q}</p>}
    </div>
  )
}
