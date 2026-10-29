import { Check, Pencil } from 'lucide-react'
import { useState, type ComponentProps, type ReactNode } from 'react'
import { practiceThisWeek, weekByDay } from '@/data/activity'
import { useGoalsEditor } from '@/lib/goalsEditor'
import type { Progress } from '@/data/progress'
import { ROLES, type Role } from '@/data/curriculum'
import { MAX_BANK, useGoals, WEEKLY_GOALS, type Goals } from '@/lib/goals'
import { useRole } from '@/lib/role'
import { cn } from '@/lib/utils'
import { primaryButton, quietButton } from '@/components/shared/buttons'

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
// practiced under it. A pencil at the card's top right edits the goal in place, at the card's size
// (the role is Home's top row, the bank and date Upcoming's); once the goal is reached the ring
// turns green with a check inside.
export function WeeklyGoal({ progress, className }: { progress: Progress; className?: string }) {
  const goals = useGoals()
  const role = useRole()
  const { editing, open, close, save, opener, body } = useGoalsEditor(progress)
  const done = practiceThisWeek(progress)
  return (
    <Panel
      id="week-title"
      title="Weekly goal"
      className={className}
      action={
        // Hidden while editing, not removed: its touch target sets the header's height on phones
        <button
          ref={opener}
          type="button"
          onClick={open}
          aria-label="Edit weekly goal"
          className={cn(
            'touch-target -mr-2 flex size-8 items-center justify-center rounded-md text-icon-muted transition-colors hover:bg-row hover:text-ink-strong',
            editing && 'invisible',
          )}
        >
          <Pencil aria-hidden="true" className="size-4" strokeWidth={1.75} />
        </button>
      }
    >
      {/* The form lies over the hidden ring, so the card keeps the ring's size */}
      <div ref={body} className="grid flex-1 *:col-start-1 *:row-start-1">
        <div className={cn('flex flex-col', editing && 'invisible')}>
          <GoalRing done={done} goal={goals.weeklyGoal} />
          <WeekDots progress={progress} />
        </div>
        {editing && (
          <WeeklyGoalForm
            done={done}
            onSave={(weeklyGoal) => save({ ...goals, weeklyGoal }, role)}
            onCancel={close}
          />
        )}
      </div>
    </Panel>
  )
}

const DAY_NAMES = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']

// The goal as a ring that fills as the week adds up, the count in its middle. It takes the card's
// spare height, up to 160px across. Reached, it turns Progress Green and a check sits over the count.
function GoalRing({ done, goal }: { done: number; goal: number }) {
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
  return (
    <div className={cn('relative mt-1 flex-1', reached ? 'min-h-24' : 'min-h-20')}>
      <svg
        aria-hidden="true"
        viewBox="0 0 100 100"
        className="absolute inset-0 m-auto size-full max-h-40 max-w-40"
      >
        <circle {...ring} className="stroke-ink/10" />
        {part > 0 && (
          <circle
            {...ring}
            pathLength={100}
            strokeDasharray={`${part} 100`}
            strokeLinecap="round"
            className={reached ? 'stroke-progress' : 'stroke-meter'}
          />
        )}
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
        <span className="text-[13px] text-card-body">
          of {goal}
          <span className="sr-only"> questions and concepts this week</span>
        </span>
      </p>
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
            className={cn('size-2 rounded-full', n ? 'bg-meter' : 'bg-ink/15')}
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

// The weekly goal alone, labeled by the card's title; Cancel and Save at the card's foot, and
// between them, where the card has room (index.css), the ring with the goal being picked.
function WeeklyGoalForm({
  done,
  onSave,
  onCancel,
}: {
  done: number
  onSave: (weeklyGoal: number) => void
  onCancel: () => void
}) {
  const [weekly, setWeekly] = useState(useGoals().weeklyGoal)
  return (
    <form
      onSubmit={(e) => {
        e.preventDefault()
        onSave(weekly)
      }}
      onKeyDown={(e) => {
        if (e.key !== 'Escape') return
        e.preventDefault()
        onCancel()
      }}
      className="flex flex-col"
    >
      <Select
        autoFocus
        aria-labelledby="week-title"
        value={weekly}
        onChange={(e) => setWeekly(Number(e.target.value))}
      >
        {WEEKLY_GOALS.map((n) => (
          <option key={n} value={n}>
            {n} a week
          </option>
        ))}
      </Select>
      <div className="goal-preview">
        <GoalRing done={done} goal={weekly} />
      </div>
      <div className="mt-3 flex justify-end gap-2">
        <button type="button" onClick={onCancel} className={cn(quietButton, 'min-h-11 px-4')}>
          Cancel
        </button>
        <button type="submit" className={cn(primaryButton, 'min-h-11 px-5')}>
          Save
        </button>
      </div>
    </form>
  )
}

// What the plan is tailored to (the role, which is the app's one role setting, and the bank), then
// the date and the weekly goal: a two-column grid of equal fields (one column when the card is narrow), with
// Cancel and Save under it on the right. Selects look like the role picker's.
export function GoalsForm({
  onSave,
  onCancel,
}: {
  onSave: (goals: Goals, role: Role) => void
  onCancel: () => void
}) {
  const goals = useGoals()
  const [role, setRoleChoice] = useState(useRole())
  const [bank, setBank] = useState(goals.bank)
  const [date, setDate] = useState(goals.interviewDate ?? '')
  const [weekly, setWeekly] = useState(goals.weeklyGoal)
  return (
    <form
      onSubmit={(e) => {
        e.preventDefault()
        onSave({ interviewDate: date || null, bank: bank.trim(), weeklyGoal: weekly }, role)
      }}
      onKeyDown={(e) => {
        if (e.key !== 'Escape') return
        e.preventDefault()
        onCancel()
      }}
      className="@container"
    >
      <div className="grid max-w-[560px] gap-x-4 gap-y-4 @[440px]:grid-cols-2">
        <Field label="Interviewing for">
          <Select
            // Opening the form starts on its first field
            autoFocus
            value={role}
            onChange={(e) => setRoleChoice(e.target.value as Role)}
          >
            {ROLES.map((r) => (
              <option key={r}>{r}</option>
            ))}
          </Select>
        </Field>
        <Field label="Bank" hint="Optional">
          <input
            type="text"
            value={bank}
            maxLength={MAX_BANK}
            autoComplete="organization"
            placeholder="e.g. Goldman Sachs"
            onChange={(e) => setBank(e.target.value)}
            className={FIELD}
          />
        </Field>
        <Field label="Interview date">
          <input
            type="date"
            value={date}
            onChange={(e) => setDate(e.target.value)}
            className={FIELD}
          />
        </Field>
        <Field label="Weekly goal">
          <Select value={weekly} onChange={(e) => setWeekly(Number(e.target.value))}>
            {WEEKLY_GOALS.map((n) => (
              <option key={n} value={n}>
                {n} a week
              </option>
            ))}
          </Select>
        </Field>
      </div>
      {/* Kept in sight while the fields scroll under it (Upcoming, on a short window) */}
      <div className="sticky -bottom-1 mt-2 flex justify-end gap-2 bg-surface pt-3 pb-1">
        <button type="button" onClick={onCancel} className={cn(quietButton, 'min-h-11 px-4')}>
          Cancel
        </button>
        <button type="submit" className={cn(primaryButton, 'min-h-11 px-5')}>
          Save
        </button>
      </div>
    </form>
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
