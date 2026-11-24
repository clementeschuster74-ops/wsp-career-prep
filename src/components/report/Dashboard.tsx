import { Check, Minus, Pencil, Plus } from 'lucide-react'
import { useState, type ComponentProps, type ReactNode } from 'react'
import { practiceThisWeek } from '@/data/activity'
import { saveGoals } from '@/data/plan'
import type { Progress } from '@/data/progress'
import { useGoals, WEEKLY_GOALS } from '@/lib/goals'
import { useRole } from '@/lib/role'
import { cn } from '@/lib/utils'
import { useWspGradient } from '@/lib/wspGradient'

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
        'flex min-w-0 flex-col rounded-card border border-card-border bg-surface px-5 pt-4 pb-5',
        className,
      )}
    >
      <div className="flex min-h-8 items-center justify-between gap-3">
        <h2 id={id} className="text-[15px] font-semibold text-ink-strong">
          {title}
        </h2>
        {action}
      </div>
      <div className="mt-2 flex flex-1 flex-col">{children}</div>
    </section>
  )
}

// A thin meter: the number beside it says how it's going, the fill just how full. Home's level and
// progress bars fill with Wall Street Prep's gradient.
export function Bar({
  value,
  gradient,
  className,
}: {
  value: number
  gradient?: boolean
  className?: string
}) {
  return (
    <span className={cn('block overflow-hidden rounded-full bg-ink/10', className)}>
      <span
        className={cn('meter-fill block h-full rounded-full', gradient ? 'bg-wsp' : 'bg-meter')}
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
        className="flex flex-1 items-center gap-4"
        onKeyDown={(e) => {
          if (e.key !== 'Escape' || !editing) return
          e.preventDefault()
          setEditing(false)
        }}
      >
        {/* What counts toward it; it makes way for the − and + while the goal is changed */}
        {!editing && (
          <p className="max-w-[16ch] text-[14px] leading-5 text-card-body">
            Questions answered and concepts studied this week.
          </p>
        )}
        <GoalRing
          done={done}
          goal={goals.weeklyGoal}
          onStep={editing ? step : undefined}
          lowest={at <= 0}
          highest={at >= WEEKLY_GOALS.length - 1}
        />
      </div>
    </Panel>
  )
}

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
  const wsp = useWspGradient()
  const ring = {
    cx: 50,
    cy: 50,
    r: 43,
    fill: 'none',
    strokeWidth: 12,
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
    <div className={cn('relative mt-1 flex-1 self-stretch', reached ? 'min-h-24' : 'min-h-20')}>
      <div className="absolute inset-0 flex items-center justify-center gap-4">
        {stepper(-1)}
        <div className="relative aspect-square h-full max-h-40 shrink-0">
          <svg aria-hidden="true" viewBox="0 0 100 100" className="absolute inset-0 size-full">
            {wsp.defs}
            <circle {...ring} className="stroke-ink/10" />
            {/* Always drawn so it can grow from empty; at 0 its round cap would show as a dot. Wall
                Street Prep's gradient with a soft glow, Progress Green once reached */}
            <circle
              {...ring}
              pathLength={100}
              stroke={reached ? undefined : wsp.paint}
              style={{
                strokeDasharray: `${part} 100`,
                opacity: part > 0 ? 1 : 0,
                filter: reached
                  ? undefined
                  : 'drop-shadow(0 1px 3px color-mix(in srgb, var(--color-wsp-via) 55%, transparent))',
              }}
              strokeLinecap="round"
              className={cn('goal-arc', reached && 'stroke-progress')}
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
            <span className="text-[28px] leading-8 font-semibold text-ink-strong">{done}</span>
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
