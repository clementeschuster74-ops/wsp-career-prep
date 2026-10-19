import { ArrowRight, ChevronLeft, ChevronRight, Lock } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'
import { quietButton } from '@/components/shared/buttons'
import { ScoreDot } from '@/components/questions/MetaIcons'
import type { Role } from '@/data/curriculum'
import { GAMES, isOpen, pastWeeks, today, weekOf, type GameId } from '@/data/games'
import { useProgress } from '@/data/progress'
import { useRole } from '@/lib/role'
import { cn } from '@/lib/utils'
import { GroupIt } from './GroupIt'
import { OrderUp } from './OrderUp'
import { resultLine, resultTag, weekday, weekRange } from './gameText'

// Brain Teasers: a daily Group It and a daily Order Up (see data/games). The week view has a row
// per game and a card per day; a day opens its game. Mount it as the Questions tab's content (it
// brings its own "Brain Teasers" heading); it is lazy-loadable on its own.
//
// Where it is (the week on show, or a game and its day) is `view`. Pass `view` and `onView` to keep
// it in the URL or elsewhere; without them it keeps its own. A day not open yet, or an unknown
// game or week, falls back to today and this week.
export type BrainTeasersView = { game?: GameId; day?: string; week?: string }

export function BrainTeasers({
  role,
  view,
  onView,
}: {
  role?: Role
  view?: BrainTeasersView
  onView?: (view: BrainTeasersView) => void
}) {
  const own = useRole()
  const [kept, keep] = useState<BrainTeasersView>({})
  const shown = view ?? kept
  const go = onView ?? keep
  const weeks = pastWeeks()
  const game = GAMES.find((g) => g.id === shown.game)?.id
  const day =
    shown.day && /^\d{4}-\d{2}-\d{2}$/.test(shown.day) && isOpen(shown.day) ? shown.day : today()
  const week = shown.week && weeks.includes(shown.week) ? shown.week : weeks[0]
  // Back to the week the day belongs to
  const toWeek = () => go({ week: weekOf(day)[0] === weeks[0] ? undefined : weekOf(day)[0] })

  // Opening a game, or coming back, puts focus on the new heading
  const box = useRef<HTMLDivElement>(null)
  const first = useRef(true)
  useEffect(() => {
    if (first.current) first.current = false
    else box.current?.querySelector<HTMLElement>('h2')?.focus({ preventScroll: true })
  }, [game, day])

  return (
    <div ref={box}>
      {game === 'group-it' ? (
        <GroupIt key={day} day={day} onBack={toWeek} />
      ) : game === 'order-up' ? (
        <OrderUp key={day} role={role ?? own} day={day} onBack={toWeek} />
      ) : (
        <WeekView
          week={week}
          weeks={weeks}
          onWeek={(w) => go({ week: w })}
          onPlay={(g, d) => go({ game: g, day: d, week })}
        />
      )}
    </div>
  )
}

// This week (or an earlier one from the archive), one row per game: a card a day. Today's is
// outlined, played ones say how they went, later days stay locked until they open.
function WeekView({
  week: monday,
  weeks,
  onWeek,
  onPlay,
}: {
  week: string
  weeks: string[]
  onWeek: (monday: string | undefined) => void
  onPlay: (game: GameId, day: string) => void
}) {
  const games = useProgress().games
  const now = today()
  const at = weeks.indexOf(monday)
  const days = weekOf(monday)
  const step = (i: number) =>
    i >= 0 && i < weeks.length ? onWeek(i === 0 ? undefined : weeks[i]) : undefined
  const arrow =
    'flex size-9 items-center justify-center rounded-full text-ink-strong transition-colors hover:bg-row aria-disabled:cursor-not-allowed aria-disabled:text-icon-faint aria-disabled:hover:bg-transparent max-[700px]:size-11 pointer-coarse:size-11'
  return (
    <div className="enter-fade @container">
      <h2
        tabIndex={-1}
        className="text-[18px] font-semibold tracking-[-0.015em] text-ink-strong outline-none"
      >
        Brain Teasers
      </h2>
      <p className="mt-1 text-[13px] text-card-body">
        A couple of minutes a day on the same material as your drills.
      </p>

      <div className="mt-5 flex items-center gap-1">
        <button
          type="button"
          aria-label="Earlier week"
          aria-disabled={at >= weeks.length - 1}
          onClick={() => step(at + 1)}
          className={arrow}
        >
          <ChevronLeft className="size-4" strokeWidth={2} aria-hidden="true" />
        </button>
        <button
          type="button"
          aria-label="Later week"
          aria-disabled={at === 0}
          onClick={() => step(at - 1)}
          className={arrow}
        >
          <ChevronRight className="size-4" strokeWidth={2} aria-hidden="true" />
        </button>
        {/* The arrows sit together, so they stay put as the label changes length */}
        <span aria-live="polite" className="ml-2 text-[13px] font-medium text-ink-strong">
          {at === 0 ? 'This week' : weekRange(days)}
        </span>
        {at > 0 && (
          <button type="button" onClick={() => step(0)} className={cn(quietButton, 'ml-1')}>
            Back to This Week
          </button>
        )}
      </div>

      {GAMES.map((g) => (
        <section key={g.id} aria-labelledby={`bt-${g.id}`} className="mt-7">
          <h3
            id={`bt-${g.id}`}
            className="text-[15px] font-semibold tracking-[-0.015em] text-ink-strong"
          >
            {g.name}
          </h3>
          <p className="mt-0.5 text-[13px] text-card-body">{g.blurb}</p>
          <ul className="mt-3 grid gap-2 @md:grid-cols-4 @2xl:grid-cols-7">
            {days.map((key) => {
              const played = games[`${g.id}:${key}`]
              const open = isOpen(key)
              const isToday = key === now
              const { day, date } = weekday(key)
              const tag = played && resultTag(g.id, played)
              return (
                <li key={key} className="flex">
                  <button
                    type="button"
                    disabled={!open}
                    aria-current={isToday ? 'date' : undefined}
                    aria-label={`${g.name}, ${day} ${date}${isToday ? ', today' : ''}, ${played ? resultLine(g.id, played) : open ? 'not played yet' : 'not open yet'}`}
                    onClick={() => onPlay(g.id, key)}
                    className={cn(
                      'flex min-h-14 w-full items-center justify-between gap-2 rounded-lg border px-3 py-2 text-left transition-colors @md:min-h-[84px] @md:flex-col @md:items-start @md:justify-between',
                      isToday ? 'border-brand' : 'border-card-border',
                      open ? 'bg-surface hover:bg-row' : 'cursor-not-allowed bg-transparent',
                    )}
                  >
                    <span className="flex items-baseline gap-1.5 @md:flex-col @md:gap-0">
                      <span
                        className={cn(
                          'text-[11.5px] font-medium',
                          isToday ? 'text-brand' : 'text-muted',
                        )}
                      >
                        {isToday ? 'Today' : day}
                      </span>
                      <span
                        className={cn(
                          'text-[13px] font-semibold',
                          open ? 'text-ink-strong' : 'text-muted',
                        )}
                      >
                        {date}
                      </span>
                    </span>
                    <span className="flex items-center gap-1.5 text-[12.5px]">
                      {tag ? (
                        <>
                          <ScoreDot band={tag.band} />
                          <span className="text-ink-strong">{tag.text}</span>
                        </>
                      ) : open ? (
                        <span className="flex items-center gap-1 font-medium text-ink-strong">
                          Play
                          <ArrowRight className="size-3.5" strokeWidth={2} aria-hidden="true" />
                        </span>
                      ) : (
                        <span className="flex items-center gap-1 text-muted">
                          <Lock className="size-3" strokeWidth={2} aria-hidden="true" />
                          Opens {day}
                        </span>
                      )}
                    </span>
                  </button>
                </li>
              )
            })}
          </ul>
        </section>
      ))}
    </div>
  )
}
