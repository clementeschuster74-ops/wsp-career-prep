import { useState, type KeyboardEvent, type ReactNode } from 'react'
import { segmentTab, segmentTrack, useSegmentFade } from '@/components/shared/segmented'
import type { QuestionInfo } from '@/data/questionMeta'
import { navigate } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { cn, rovingTabs } from '@/lib/utils'
import { BANDS, day, duration, type Band } from './data'

// The command center's parts: stats in a hairline grid, charts in one hue (the chart step of Meter
// Cyan) with a readout above each that follows the pointer or the arrow keys, drill bands in the
// score-dot colors with a legend, and plain tables that drop secondary columns on phones.

// A rate or average passes its n, shown after the label.
export function Stat({ label, value, n }: { label: string; value: string; n?: number }) {
  return (
    <div className="flex min-w-0 flex-col-reverse justify-end gap-1 bg-surface px-4 py-3.5">
      <dt className="text-[12.5px] leading-snug text-muted">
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
    <dl className="mt-7 grid grid-cols-2 gap-px overflow-hidden rounded-xl border border-card-border bg-card-border sm:grid-cols-5 max-sm:[&>:last-child:nth-child(odd)]:col-span-2">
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
        'min-w-0 rounded-xl border border-card-border bg-surface p-4 sm:p-5',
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
  // Wider than a phone, it scrolls sideways and fades at the edge, never cutting a tab off.
  const { track, fade } = useSegmentFade(value)
  return (
    <div
      ref={track}
      role="tablist"
      aria-label={label}
      className={segmentTrack}
      style={fade}
      {...rovingTabs}
    >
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
    </div>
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
      <p className="text-[13px] text-muted">
        {day(shown.day)} ·{' '}
        <span className="font-semibold text-ink-strong">{format(shown.value)}</span>
      </p>
      <div className="mt-2 text-[11.5px] text-muted tabular-nums">{max ? format(max) : ''}</div>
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
      <div className="mt-1.5 flex justify-between text-[11.5px] text-muted">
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

const WEEKDAYS = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
// Active time by weekday and hour (UTC): one hue, light to dark; the readout above names each hour.
export function Heatmap({
  cells,
}: {
  cells: { weekday: number; hour: number; seconds: number }[]
}) {
  const grid = Array.from({ length: 7 * 24 }, () => 0)
  for (const c of cells) grid[c.weekday * 24 + c.hour] += c.seconds
  const max = Math.max(...grid)
  const busiest = grid
    .map((s, i) => ({ s, i }))
    .filter((c) => c.s)
    .sort((a, b) => b.s - a.s)
  const { at, setAt, onKeyDown, clear } = useReadout(grid.length, busiest[0]?.i ?? 0)
  const shown = at ?? busiest[0]?.i
  const name = (i: number) =>
    `${WEEKDAYS[Math.floor(i / 24)]} ${String(i % 24).padStart(2, '0')}:00`
  const level = (s: number) => (s ? Math.max(0.15, s / max) : 0)
  return (
    <figure>
      <p className="text-[13px] text-muted">
        {shown === undefined ? (
          'No time recorded yet.'
        ) : (
          <>
            {name(shown)} UTC ·{' '}
            <span className="font-semibold text-ink-strong">{duration(grid[shown])}</span>
          </>
        )}
      </p>
      <div
        role="img"
        tabIndex={0}
        aria-label={`Active time by weekday and hour, UTC. Busiest: ${
          busiest
            .slice(0, 3)
            .map((c) => `${name(c.i)} (${duration(c.s)})`)
            .join(', ') || 'none yet'
        }. The arrow keys read each hour above.`}
        onKeyDown={(e) => onKeyDown(e, 24)}
        onPointerLeave={clear}
        onBlur={clear}
        className="mt-3 grid grid-cols-[2.25rem_1fr] gap-x-2 gap-y-0.5"
      >
        {WEEKDAYS.map((w, d) => (
          <div key={w} className="contents">
            <span className="text-[11.5px] leading-[14px] text-muted">{w}</span>
            <div className="grid grid-cols-24 gap-0.5">
              {grid.slice(d * 24, d * 24 + 24).map((s, h) => {
                const i = d * 24 + h
                return (
                  <div
                    key={h}
                    onPointerEnter={() => setAt(i)}
                    className={cn(
                      'h-3.5 rounded-[2px]',
                      s ? 'bg-chart' : 'bg-row',
                      at === i && 'ring-2 ring-ink-strong',
                    )}
                    style={s ? { opacity: level(s) } : undefined}
                  />
                )
              })}
            </div>
          </div>
        ))}
        <span />
        <div className="mt-1 flex justify-between text-[11.5px] text-muted">
          <span>00:00</span>
          <span>12:00</span>
          <span>23:00</span>
        </div>
      </div>
    </figure>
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
          <div className="flex items-baseline justify-between gap-3 text-[13px]">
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
      {label && <p className="mb-1.5 text-[12.5px] text-muted">{label}</p>}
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
        <ul className="mt-2 flex flex-wrap gap-x-4 gap-y-1 text-[12.5px] text-muted">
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
    <div className="overflow-x-auto rounded-xl border border-card-border bg-surface">
      <table className="w-full text-left text-[13.5px]">
        <thead>
          <tr className="border-b border-card-border text-[12px] text-muted">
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
      <span className="block text-[12px] whitespace-nowrap text-muted">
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
      {info && (
        <p className="mt-0.5 line-clamp-2 text-[12.5px] leading-snug text-muted">{info.q}</p>
      )}
    </div>
  )
}
