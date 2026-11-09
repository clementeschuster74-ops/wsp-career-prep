import { useMemo, useRef, useState } from 'react'
import { ScoreDot } from '@/components/questions/MetaIcons'
import { bandLabel, bandOf } from '@/data/questionMeta'
import { scoreByWeek } from '@/data/activity'
import type { Progress } from '@/data/progress'
import { useIndicator } from '@/lib/motion'
import { Panel } from './Dashboard'

// Whether the student is improving: how their drills went each of the last 12 weeks, one column
// per week, against the bands (Shaky, Almost There, Nailed It), never as numbers: their marks sit
// on the gridlines, their names for screen readers. Weeks without a scored drill stay empty rather
// than reading as Shaky; with none at all the grid is drawn empty, under one short line.

const WEEKS = 12
const date = (t: number) =>
  new Date(t).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })
const plural = (n: number, word: string) => `${n} ${word}${n === 1 ? '' : 's'}`
// The bands on their gridlines: Nailed It at the top, Almost There where it begins, Shaky at the foot
const MARKS = [
  { band: 'nailed', name: 'Nailed It', at: 'top-0 -translate-y-1/2' },
  { band: 'almost', name: 'Almost There', at: 'top-[30%] -translate-y-1/2' },
  { band: 'shaky', name: 'Shaky', at: 'bottom-0 translate-y-1/2' },
] as const

export function ScoreTrend({ progress, className }: { progress: Progress; className?: string }) {
  const weeks = useMemo(() => scoreByWeek(progress, WEEKS), [progress])
  const last = WEEKS - 1
  const [selected, setSelected] = useState(last)
  const [shown, setShown] = useState(last)
  const refs = useRef<(HTMLButtonElement | null)[]>([])
  // A short mark under the week the line below describes
  const marker = useIndicator<HTMLDivElement>(shown, '[data-shown]')
  const empty = !weeks.some((w) => w.average !== null)
  const weekName = (i: number) => (i === last ? 'This week' : `Week of ${date(weeks[i].start)}`)
  // The whole sentence, for screen readers: each column's name and the live line
  const describe = (i: number) => {
    const w = weeks[i]
    return w.average === null
      ? `${weekName(i)}: no scored drills`
      : `${weekName(i)}: ${bandLabel(w.average)} on average across ${plural(w.answers, 'answer')}`
  }
  const move = (i: number) => {
    const next = Math.max(0, Math.min(last, i))
    setSelected(next)
    setShown(next)
    refs.current[next]?.focus()
  }
  return (
    <Panel id="trend-title" title="Score trend" className={className}>
      <div className="mt-2 flex gap-2">
        {/* The scale in bands, never numbers: where Shaky starts, and where Almost There and Nailed
            It begin, each on its gridline */}
        <div className="relative h-[136px] w-4 shrink-0">
          {MARKS.map(({ band, name, at }) => (
            <span key={band} className={`absolute right-0 flex ${at}`}>
              <ScoreDot band={band} />
              <span className="sr-only">{name}</span>
            </span>
          ))}
        </div>
        <div className="relative min-w-0 flex-1">
          <div aria-hidden="true" className="absolute inset-x-0 top-0 h-[136px]">
            <span className="absolute inset-x-0 top-0 border-t border-card-border" />
            <span className="absolute inset-x-0 top-[30%] border-t border-card-border" />
            <span className="absolute inset-x-0 bottom-0 border-t border-card-border-hover" />
          </div>
          {empty ? (
            <div className="h-[136px]" />
          ) : (
            <div
              ref={marker}
              role="group"
              aria-label="Average score by week"
              className="slide-indicator slide-underline grid h-[136px] grid-cols-12 gap-1 before:top-1"
            >
              {weeks.map((w, i) => (
                <button
                  key={w.start}
                  ref={(el) => {
                    refs.current[i] = el
                  }}
                  type="button"
                  tabIndex={i === selected ? 0 : -1}
                  data-shown={i === shown || undefined}
                  aria-label={describe(i)}
                  onMouseEnter={() => setShown(i)}
                  onFocus={() => setShown(i)}
                  onClick={() => move(i)}
                  onKeyDown={(e) => {
                    const to = { ArrowLeft: i - 1, ArrowRight: i + 1, Home: 0, End: last }[e.key]
                    if (to === undefined) return
                    e.preventDefault()
                    move(to)
                  }}
                  className="group flex h-full items-end justify-center rounded-md outline-offset-2 focus-visible:outline-2"
                  // A column, not a control on its own: the phone touch-target minimum width
                  // would push twelve of them past the card.
                  style={{ minWidth: 0 }}
                >
                  {w.average !== null && (
                    <span
                      className="trend-bar block w-full max-w-6 rounded-t-[4px] bg-chart group-hover:opacity-80"
                      style={
                        {
                          // Staggered left to right, counting only weeks with a bar
                          '--i': weeks.slice(0, i).filter((v) => v.average !== null).length,
                          height: `${Math.max(2, w.average * 10)}%`,
                        } as React.CSSProperties
                      }
                    />
                  )}
                </button>
              ))}
            </div>
          )}
          <div aria-hidden="true" className="mt-2 grid grid-cols-12 gap-1 text-[11px] text-muted">
            {weeks.map((w, i) => (
              <span key={w.start} className="text-center whitespace-nowrap">
                {i === last ? 'Now' : i % 4 === 0 ? date(w.start) : ''}
              </span>
            ))}
          </div>
        </div>
      </div>
      {empty ? (
        <p className="mt-3 text-[12px] text-card-body">
          <span aria-hidden="true">After your first drill</span>
          <span className="sr-only">
            Your weekly average shows up here after your first scored drill, so you can see whether
            you’re improving.
          </span>
        </p>
      ) : (
        // The week you point at: its name and its band; the sentence is for screen readers
        <p aria-live="polite" className="mt-3 flex items-center gap-1.5 text-[12px] text-card-body">
          <span className="sr-only">{describe(shown)}</span>
          <span aria-hidden="true" className="flex items-center gap-1.5">
            {weekName(shown)}
            <span aria-hidden="true">·</span>
            {weeks[shown].average === null ? (
              <span>No scored drills</span>
            ) : (
              <>
                <ScoreDot band={bandOf(weeks[shown].average)} />
                <span className="font-medium text-ink-strong">
                  {bandLabel(weeks[shown].average)}
                </span>
              </>
            )}
          </span>
        </p>
      )}
    </Panel>
  )
}
