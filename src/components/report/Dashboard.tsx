import { Check, Minus, Pencil, Plus } from 'lucide-react'
import { useState, type ComponentProps, type ReactNode } from 'react'
import { practiceThisWeek, weekByDay } from '@/data/activity'
import { saveGoals } from '@/data/plan'
import type { Progress } from '@/data/progress'
import { useGoals, WEEKLY_GOALS } from '@/lib/goals'
import { useRole } from '@/lib/role'
import { cn } from '@/lib/utils'

// Home's cards: a heading inside a card, with an optional action at its right, like every
// section on the page.

export function Panel({
  id,
  title,
  action,
  className,
  children,
}: {
  id: string
  title: string
  action?: React.ReactNode
  className?: string
  children: React.ReactNode
}) {
  return (
    <section
      aria-labelledby={id}
      className={cn(
        'flex min-w-0 flex-col rounded-xl border border-card-border bg-surface px-5 pt-4 pb-5',
        className,
      )}
    >
      <div className="flex min-h-8 items-center justify-between gap-3">
        <h2 id={id} className="text-[14px] font-semibold text-ink-strong">
          {title}
        </h2>
        {action}
      </div>
      <div className="mt-2 flex flex-1 flex-col">{children}</div>
    </section>
  )
}

// A thin meter: the number beside it says how it's going, the fill just how full.
export function Bar({ value, className }: { value: number; className?: string }) {
  return (
    <span className={cn('block overflow-hidden rounded-full bg-ink/10', className)}>
      <span
        className="meter-fill block h-full rounded-full bg-meter"
        style={{ width: `${Math.round(Math.min(1, Math.max(0, value)) * 100)}%` }}
      />
    </span>
  )
}

// The weekly goal: a ring that fills with this week's questions and concepts, and the days you
// practiced under it. The pencil at the card's top right turns into a check (Done) and puts − and +
// either side of the ring: each steps the goal (5 to 50) and saves it at once, the ring easing to
// it, so nothing on the card moves and nothing opens over it (the role is Home's top row, the bank
// and date Upcoming's). Once the goal is reached the ring turns green with a check inside.
export function WeeklyGoal({ progress, className }: { progress: Progress; className?: string }) {
  const goals = useGoals()
  const role = useRole()
  const [editing, setEditing] = useState(false)
  const done = practiceThisWeek(progress)
  const at = (WEEKLY_GOALS as readonly number[]).indexOf(goals.weeklyGoal)
  const step = (by: -1 | 1) =>
    saveGoals(goals, { ...goals, weeklyGoal: WEEKLY_GOALS[at + by] }, role, progress)
  return (
    <Panel
      id="week-title"
      title="Weekly goal"
      className={className}
      action={
        <button
          type="button"
          aria-label="Change weekly goal"
          aria-pressed={editing}
          onClick={() => setEditing(!editing)}
          className={cn(
            'touch-target -mr-2 flex size-8 items-center justify-center rounded-md transition-colors hover:bg-row hover:text-ink-strong',
            editing ? 'text-brand' : 'text-icon-muted',
          )}
        >
          {editing ? (
            <Check aria-hidden="true" className="size-4.5" strokeWidth={2.25} />
          ) : (
            <Pencil aria-hidden="true" className="size-4" strokeWidth={1.75} />
          )}
        </button>
      }
    >
      <div
        className="flex flex-1 flex-col"
        onKeyDown={(e) => {
          if (e.key !== 'Escape' || !editing) return
          e.preventDefault()
          setEditing(false)
        }}
      >
        <GoalRing
          done={done}
          goal={goals.weeklyGoal}
          onStep={editing ? step : undefined}
          lowest={at <= 0}
          highest={at >= WEEKLY_GOALS.length - 1}
        />
        <WeekDots progress={progress} />
      </div>
    </Panel>
  )
}

const DAY_NAMES = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']

// The goal as a ring that fills as the week adds up (easing to each new length), the count in its
// middle. It takes the card's spare height, up to 160px across. While the goal is being changed, a
// round − and + sit either side of it, the row centered so the ring keeps its place. Reached, it
// turns Progress Green and a check sits over the count.
function GoalRing({
  done,
  goal,
  onStep,
  lowest,
  highest,
}: {
  done: number
  goal: number
  onStep?: (by: -1 | 1) => void
  lowest: boolean
  highest: boolean
}) {
  const part = Math.min(1, done / goal) * 100
  const reached = done >= goal
  const ring = {
    cx: 50,
    cy: 50,
    r: 44,
    fill: 'none',
    strokeWidth: 8,
    transform: 'rotate(-90 50 50)',
  }
  const stepper = (by: -1 | 1) =>
    onStep && (
      <button
        type="button"
        onClick={() => onStep(by)}
        disabled={by < 0 ? lowest : highest}
        aria-label={by < 0 ? 'Lower weekly goal' : 'Raise weekly goal'}
        className="enter-fade flex size-11 shrink-0 items-center justify-center rounded-full border border-control-border text-ink-strong transition-colors hover:bg-row disabled:opacity-40 disabled:hover:bg-transparent"
      >
        {by < 0 ? (
          <Minus aria-hidden="true" className="size-4.5" strokeWidth={2} />
        ) : (
          <Plus aria-hidden="true" className="size-4.5" strokeWidth={2} />
        )}
      </button>
    )
  return (
    <div className={cn('relative mt-1 flex-1', reached ? 'min-h-24' : 'min-h-20')}>
      <div className="absolute inset-0 flex items-center justify-center gap-4">
        {stepper(-1)}
        <div className="relative aspect-square h-full max-h-40 shrink-0">
          <svg aria-hidden="true" viewBox="0 0 100 100" className="absolute inset-0 size-full">
            <circle {...ring} className="stroke-ink/10" />
            {/* Always drawn so it can grow from empty; at 0 its round cap would show as a dot */}
            <circle
              {...ring}
              pathLength={100}
              style={{ strokeDasharray: `${part} 100`, opacity: part > 0 ? 1 : 0 }}
              strokeLinecap="round"
              className={cn('goal-arc', reached ? 'stroke-progress' : 'stroke-meter')}
            />
          </svg>
          <p className="absolute inset-0 flex flex-col items-center justify-center tabular-nums">
            {reached && (
              <>
                <span
                  aria-hidden="true"
                  className="flex size-5 items-center justify-center rounded-full bg-progress text-on-ink"
                >
                  <Check className="size-3.5" strokeWidth={3.5} />
                </span>
                <span className="sr-only">Goal reached: </span>
              </>
            )}
            <span className="text-[28px] leading-8 font-bold text-ink-strong">{done}</span>
            {/* Read out as it changes */}
            <span aria-live="polite" className="text-[13px] text-card-body">
              of {goal}
              <span className="sr-only"> questions and concepts this week</span>
            </span>
          </p>
        </div>
        {stepper(1)}
      </div>
    </div>
  )
}

// This week day by day, Sunday to Saturday: a filled dot for each day with practice, today's letter
// in bold.
function WeekDots({ progress }: { progress: Progress }) {
  const week = weekByDay(progress)
  // As of when Home opened
  const [today] = useState(() => new Date().getDay())
  return (
    <ol aria-label="This week, day by day" className="mt-2 grid grid-cols-7">
      {week.map((n, i) => (
        <li
          key={DAY_NAMES[i]}
          aria-label={`${DAY_NAMES[i]}: ${n}`}
          className="flex flex-col items-center gap-1.5"
        >
          <span
            aria-hidden="true"
            className={cn(
              'size-2 rounded-full',
              n ? 'bg-meter' : i === today ? 'ring-[1.5px] ring-brand' : 'bg-ink/15',
            )}
          />
          <span
            aria-hidden="true"
            className={cn(
              'text-[12px] leading-none',
              i === today ? 'font-semibold text-ink-strong' : 'text-muted',
            )}
          >
            {DAY_NAMES[i][0]}
          </span>
        </li>
      ))}
    </ol>
  )
}

const FIELD =
  'block min-h-11 w-full min-w-0 rounded-lg border border-control-border bg-surface px-3 text-[14px] text-ink-strong placeholder:text-muted-faint hover:border-card-border-hover'

// A labeled field: the label (and a quiet hint beside it) over the control.
export function Field({
  label,
  hint,
  children,
}: {
  label: string
  hint?: string
  children: ReactNode
}) {
  return (
    <label className="block min-w-0">
      <span className="mb-1.5 flex items-baseline gap-1.5 text-[12.5px] font-medium text-ink">
        {label}
        {hint && <span className="font-normal text-muted">{hint}</span>}
      </span>
      {children}
    </label>
  )
}

// A text or date input drawn like the role picker.
export function Input(props: ComponentProps<'input'>) {
  return <input {...props} className={cn(FIELD, props.className)} />
}

// A select drawn like the fields around it; its chevron is every select's (index.css).
export function Select(props: ComponentProps<'select'>) {
  return <select {...props} className={cn(FIELD, 'truncate')} />
}
