import { useLayoutEffect, useMemo, useRef, useState } from 'react'
import {
  activityByDay,
  dayKey,
  practiceByTopic,
  practiceStats,
  startOfDay,
  total,
  type Day,
} from '@/data/activity'
import type { Progress } from '@/data/progress'
import { cn } from '@/lib/utils'

// Practice over time, in one card. Overview: the figures for a range, and a grid of the past year,
// one square per day, shaded by how much was practiced (narrower spaces show the last 26 or 13
// weeks; see .practice-grid in index.css). Topics: where that practice went.

const WEEKS = 52
const RANGES = [
  { id: 7, label: '7 days' },
  { id: 30, label: '30 days' },
  { id: null, label: 'All time' },
] as const
const VIEWS = [
  { id: 'overview', label: 'Overview' },
  { id: 'topics', label: 'Topics' },
] as const
// Squares darken in Bankers' Green: none, 1–2, 3–5, 6–9, 10+ in a day. An empty day is a faint
// ink tint so the grid's shape still reads; the first green step stays clearly apart from it.
const SHADES = [
  'color-mix(in oklab, var(--color-ink) 8%, var(--color-surface))',
  'color-mix(in oklab, var(--color-brand) 55%, var(--color-surface))',
  'color-mix(in oklab, var(--color-brand) 70%, var(--color-surface))',
  'color-mix(in oklab, var(--color-brand) 85%, var(--color-surface))',
  'var(--color-brand)',
]
const shade = (n: number) => (n === 0 ? 0 : n < 3 ? 1 : n < 6 ? 2 : n < 10 ? 3 : 4)
const plural = (n: number, word: string) => `${n} ${word}${n === 1 ? '' : 's'}`

export function Practice({ progress }: { progress: Progress }) {
  const [range, setRange] = useState<number | null>(30)
  const [view, setView] = useState<'overview' | 'topics'>('overview')
  // Topics keeps at least the Overview's height, so switching views doesn't move the page.
  const [minHeight, setMinHeight] = useState<number>()
  const panelRef = useRef<HTMLDivElement>(null)
  const show = (v: typeof view) => {
    if (view === 'overview') setMinHeight(panelRef.current?.offsetHeight)
    setView(v)
  }
  const stats = useMemo(() => practiceStats(progress, range), [progress, range])
  const topics = useMemo(() => practiceByTopic(progress, range), [progress, range])
  const days = useMemo(() => activityByDay(progress), [progress])
  const empty = days.size === 0
  const rangeName = RANGES.find((r) => r.id === range)!.label.toLowerCase()
  const figures = [
    { label: 'Questions answered', value: stats.answered },
    { label: 'Concepts studied', value: stats.concepts },
    { label: 'Active days', value: stats.activeDays },
    stats.streak || stats.sinceLast === null
      ? { label: 'Streak', value: plural(stats.streak, 'day') }
      : {
          label: 'Last practice',
          value: stats.sinceLast === 1 ? 'Yesterday' : `${plural(stats.sinceLast, 'day')} ago`,
        },
  ]
  return (
    <section aria-labelledby="practice-title" className="mt-8">
      <h2
        id="practice-title"
        className="flex min-h-8 items-center text-[15px] font-semibold text-ink-strong"
      >
        Practice
      </h2>
      <div className="mt-3 rounded-xl border border-card-border bg-surface px-5 pt-1 pb-4">
        {empty ? (
          <p className="pt-3 pb-4 text-[13px] text-card-body">
            Every question you answer and concept you study shows up here, one square per day.
          </p>
        ) : (
          // On phones the range sits on its own row, so the tabs keep the dividing line.
          <div className="flex flex-wrap items-end justify-between gap-x-4 sm:border-b sm:border-card-border">
            <div
              role="tablist"
              aria-label="Practice view"
              className="flex w-full gap-5 border-b border-card-border sm:w-auto sm:border-b-0"
            >
              {VIEWS.map((v) => (
                <button
                  key={v.id}
                  id={`practice-tab-${v.id}`}
                  type="button"
                  role="tab"
                  aria-selected={view === v.id}
                  aria-controls="practice-panel"
                  tabIndex={view === v.id ? 0 : -1}
                  onClick={() => show(v.id)}
                  onKeyDown={(e) => {
                    if (!['ArrowLeft', 'ArrowRight', 'Home', 'End'].includes(e.key)) return
                    e.preventDefault()
                    const other = view === 'overview' ? 'topics' : 'overview'
                    const to = e.key === 'Home' ? 'overview' : e.key === 'End' ? 'topics' : other
                    show(to)
                    document.getElementById(`practice-tab-${to}`)?.focus()
                  }}
                  className="-mb-px min-h-11 border-b-2 border-transparent text-[13px] text-card-body hover:text-ink-strong aria-selected:border-brand aria-selected:font-medium aria-selected:text-ink-strong"
                >
                  {v.label}
                </button>
              ))}
            </div>
            <div
              role="group"
              aria-label="Range"
              className="mt-3 mb-2 flex rounded-lg bg-tab p-0.5 sm:mt-0"
            >
              {RANGES.map((r) => (
                <button
                  key={r.label}
                  type="button"
                  aria-pressed={range === r.id}
                  onClick={() => setRange(r.id)}
                  className="min-h-8 rounded-md px-3 text-[12.5px] text-card-body aria-pressed:bg-surface aria-pressed:font-medium aria-pressed:text-ink-strong"
                >
                  {r.label}
                </button>
              ))}
            </div>
          </div>
        )}
        <div
          ref={panelRef}
          id="practice-panel"
          style={{ minHeight: view === 'topics' ? minHeight : undefined }}
          role={empty ? undefined : 'tabpanel'}
          aria-labelledby={empty ? undefined : `practice-tab-${view}`}
        >
          {view === 'topics' && !empty ? (
            <TopicShares topics={topics} rangeName={rangeName} />
          ) : (
            <>
              {!empty && (
                <dl className="grid grid-cols-2 gap-x-6 py-4 sm:grid-cols-4">
                  {figures.map((f) => (
                    <div key={f.label} className="flex min-w-0 flex-col justify-between py-1">
                      <dt className="text-[12px] text-card-body">{f.label}</dt>
                      <dd className="mt-0.5 text-[20px] leading-7 font-semibold text-ink-strong tabular-nums">
                        {f.value}
                      </dd>
                    </div>
                  ))}
                </dl>
              )}
              <ActivityGrid days={days} />
            </>
          )}
        </div>
      </div>
    </section>
  )
}

// Each topic's share of the practice in the range.
function TopicShares({
  topics,
  rangeName,
}: {
  topics: ReturnType<typeof practiceByTopic>
  rangeName: string
}) {
  if (!topics.length)
    return (
      <p className="py-8 text-center text-[13px] text-card-body">
        No practice {rangeName === 'all time' ? 'yet' : `in the last ${rangeName}`}.
      </p>
    )
  const sum = topics.reduce((n, t) => n + t.total, 0)
  // Wide cards read in two columns, top to bottom, so ten topics fit the Overview's height.
  const rows = Math.ceil(topics.length / 2)
  return (
    <ul
      aria-label="Practice by topic"
      className="lg:grid lg:grid-flow-col lg:grid-cols-2 lg:gap-x-8"
      style={{ gridTemplateRows: `repeat(${rows}, auto)` }}
    >
      {topics.map((t, i) => {
        const share = t.total / sum
        return (
          <li
            key={t.topic}
            className={cn(
              'py-2.5',
              i > 0 && 'border-t border-card-border',
              i === rows && 'lg:border-t-0',
            )}
          >
            <div className="flex items-baseline justify-between gap-3">
              <p className="flex min-w-0 flex-wrap items-baseline gap-x-2">
                <span className="max-w-full truncate text-[13.5px] font-medium text-ink-strong">
                  {t.topic}
                </span>
                <span className="text-[12px] text-card-body tabular-nums">
                  {[
                    t.answered && `${plural(t.answered, 'question')} answered`,
                    t.concepts && `${plural(t.concepts, 'concept')} studied`,
                  ]
                    .filter(Boolean)
                    .join(' · ')}
                </span>
              </p>
              <span className="text-[13px] text-ink tabular-nums">{Math.round(share * 100)}%</span>
            </div>
            <span className="mt-1.5 block h-1.5 overflow-hidden rounded-full bg-ink/10">
              <span
                className="block h-full rounded-full bg-meter"
                style={{ width: `${share * 100}%` }}
              />
            </span>
          </li>
        )
      })}
    </ul>
  )
}

function ActivityGrid({ days }: { days: Map<string, Day> }) {
  // Columns are weeks (Sunday on top), ending with this week; days after today stay blank.
  const [today] = useState(() => startOfDay(Date.now()))
  const first = new Date(today)
  first.setDate(first.getDate() - new Date(today).getDay() - 7 * (WEEKS - 1))
  const cells = Array.from({ length: WEEKS * 7 }, (_, i) => {
    const d = new Date(first)
    d.setDate(first.getDate() + i)
    return d
  })
  const lastIndex = cells.findIndex((d) => d.getTime() === today)
  const [selected, setSelected] = useState(lastIndex)
  // The hovered or focused day, shown in a small label above its square.
  const [tip, setTip] = useState<number | null>(null)
  const refs = useRef<(HTMLButtonElement | null)[]>([])
  const boxRef = useRef<HTMLDivElement>(null)
  const tipRef = useRef<HTMLDivElement>(null)
  const describe = (i: number) => {
    const d = cells[i]
    const day = days.get(dayKey(d.getTime()))
    const date = d.toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric' })
    if (!total(day)) return `${date}: no practice`
    return `${date}: ${plural(day!.answered, 'question')} answered, ${plural(day!.concepts, 'concept')} studied`
  }
  // Narrow cards hide the oldest weeks; focus never goes before the oldest day shown.
  const firstShown = () => refs.current.findIndex((el) => el?.offsetParent)
  const move = (i: number) => {
    const next = Math.max(firstShown(), Math.min(lastIndex, i))
    setSelected(next)
    refs.current[next]?.focus()
  }
  // Centered above the square, kept within the grid's width.
  useLayoutEffect(() => {
    const cell = tip === null ? null : refs.current[tip]
    const box = boxRef.current
    const el = tipRef.current
    if (!cell || !box || !el) return
    const b = box.getBoundingClientRect()
    const c = cell.getBoundingClientRect()
    const left = c.left - b.left + c.width / 2 - el.offsetWidth / 2
    el.style.left = `${Math.max(0, Math.min(b.width - el.offsetWidth, left))}px`
    el.style.top = `${c.top - b.top - el.offsetHeight - 6}px`
  }, [tip])
  const keys: Record<string, number> = { ArrowUp: -1, ArrowDown: 1, ArrowLeft: -7, ArrowRight: 7 }
  const jumps: Record<string, number> = { Home: 0, End: lastIndex }

  return (
    <div className="practice-grid">
      <div ref={boxRef} className="relative mx-auto w-fit max-w-full">
        <div className="flex gap-2">
          <div
            aria-hidden="true"
            className="grid grid-rows-[16px_repeat(7,var(--cell))] gap-[3px] text-[11px] leading-[var(--cell)] text-muted"
          >
            <span />
            {['', 'Mon', '', 'Wed', '', 'Fri', ''].map((d, i) => (
              <span key={i}>{d}</span>
            ))}
          </div>
          <div
            role="group"
            aria-label="Practice by day"
            className="flex gap-[3px]"
            onMouseLeave={() => setTip(null)}
            // Leaving the grid returns its tab stop to today, which every width shows.
            onBlur={(e) => {
              if (!e.currentTarget.contains(e.relatedTarget)) setSelected(lastIndex)
            }}
          >
            {Array.from({ length: WEEKS }, (_, w) => {
              const start = cells[w * 7]
              // A month's name sits over its first full week.
              const month = start.getDate() <= 7
              return (
                <div
                  key={w}
                  className={cn(
                    // Fixed-width columns: a month name overflows instead of widening its week.
                    'grid grid-cols-[var(--cell)] grid-rows-[16px_repeat(7,var(--cell))] gap-[3px]',
                    w < WEEKS - 26 ? 'practice-old' : w < WEEKS - 13 && 'practice-recent',
                  )}
                >
                  <span
                    aria-hidden="true"
                    className="text-[11px] leading-3 whitespace-nowrap text-muted"
                  >
                    {month ? start.toLocaleDateString('en-US', { month: 'short' }) : ''}
                  </span>
                  {cells.slice(w * 7, w * 7 + 7).map((d, r) => {
                    const i = w * 7 + r
                    if (i > lastIndex) return <span key={r} />
                    const n = total(days.get(dayKey(d.getTime())))
                    return (
                      <button
                        key={r}
                        ref={(el) => {
                          refs.current[i] = el
                        }}
                        type="button"
                        tabIndex={i === selected ? 0 : -1}
                        aria-label={describe(i)}
                        onMouseEnter={() => setTip(i)}
                        onFocus={() => setTip(i)}
                        onBlur={() => setTip(null)}
                        onClick={() => move(i)}
                        onKeyDown={(e) => {
                          const to = e.key in keys ? i + keys[e.key] : jumps[e.key]
                          if (to === undefined) return
                          e.preventDefault()
                          // Arrows stop at the oldest week shown; Home goes to its first day.
                          if (e.key === 'Home' || to >= firstShown()) move(to)
                        }}
                        className="size-(--cell) rounded-[3px] outline-offset-1 focus-visible:outline-2"
                        style={{ background: SHADES[shade(n)] }}
                      />
                    )
                  })}
                </div>
              )
            })}
          </div>
        </div>
        {tip !== null && (
          <div
            ref={tipRef}
            aria-hidden="true"
            className="pointer-events-none absolute z-10 rounded-md bg-ink-strong px-2.5 py-1 text-[13px] font-medium whitespace-nowrap text-on-ink tabular-nums shadow-lg motion-safe:transition-opacity motion-safe:duration-[120ms] starting:opacity-0"
          >
            {cells[tip].toLocaleDateString('en-US', { month: 'short', day: 'numeric' })} —{' '}
            {total(days.get(dayKey(cells[tip].getTime())))}
          </div>
        )}
        <div className="mt-3 flex justify-end text-[12px]">
          <p aria-hidden="true" className="flex items-center gap-1 text-muted">
            Less
            {SHADES.map((s) => (
              <span key={s} className="size-3 rounded-[3px]" style={{ background: s }} />
            ))}
            More
          </p>
        </div>
      </div>
    </div>
  )
}
