import { ArrowRight, CalendarDays, ChevronDown } from 'lucide-react'
import { useRef, useState, type ComponentProps, type ReactNode } from 'react'
import { flushSync } from 'react-dom'
import { dayKey, practiceThisWeek } from '@/data/activity'
import { mockTitle, mocksByDate, type MockInterview, type Progress } from '@/data/progress'
import { replan } from '@/data/plan'
import { ROLES, type Role } from '@/data/curriculum'
import { daysUntil, MAX_BANK, setGoals, useGoals, WEEKLY_GOALS, type Goals } from '@/lib/goals'
import { setRole, useRole } from '@/lib/role'
import { navigate } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { useHeightShift } from '@/lib/motion'
import { cn } from '@/lib/utils'
import { primaryButton, quietButton, secondaryButton } from '@/components/shared/buttons'
import { PlanLine } from './StudyPlan'

// The Progress dashboard's smaller panels: this week against the student's goal and their mock
// interviews. Each is a heading over one card, like every section on the page.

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
    <section aria-labelledby={id} className={cn('flex min-w-0 flex-col', className)}>
      <div className="flex min-h-8 items-center justify-between gap-3">
        <h2 id={id} className="text-[15px] font-semibold text-ink-strong">
          {title}
        </h2>
        {action}
      </div>
      <div className="mt-3 flex-1 rounded-xl border border-card-border bg-surface px-5 py-4">
        {children}
      </div>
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

export function ThisWeek({ progress }: { progress: Progress }) {
  const goals = useGoals()
  const role = useRole()
  const [editing, setEditing] = useState(false)
  const editButton = useRef<HTMLButtonElement>(null)
  // The card eases to the form's height and back, so the page below doesn't jump.
  const body = useHeightShift<HTMLDivElement>(editing)
  // Closing the form puts focus back on Edit goals, which it replaced.
  const close = () => {
    flushSync(() => setEditing(false))
    editButton.current?.focus()
  }
  // A new role, bank, date or weekly goal rebuilds the plan from that role's test.
  const save = (next: Goals, nextRole: Role) => {
    const changed =
      nextRole !== role ||
      next.interviewDate !== goals.interviewDate ||
      next.bank !== goals.bank ||
      next.weeklyGoal !== goals.weeklyGoal
    setRole(nextRole)
    setGoals(next)
    if (changed) replan(nextRole, next, progress)
    close()
  }
  const done = practiceThisWeek(progress)
  const left = goals.weeklyGoal - done
  return (
    <Panel
      id="week-title"
      title="This week"
      action={
        !editing && (
          <button
            ref={editButton}
            type="button"
            onClick={() => setEditing(true)}
            className={quietButton}
          >
            Edit goals
          </button>
        )
      }
    >
      <div ref={body}>
        {editing ? (
          <GoalsForm onSave={save} onCancel={close} />
        ) : (
          <>
            <p className="text-[13px] text-card-body">
              <span className="text-[20px] leading-7 font-semibold text-ink-strong">{done}</span>
              {` of ${goals.weeklyGoal} questions and concepts`}
            </p>
            <Bar value={done / goals.weeklyGoal} className="mt-2 h-1.5" />
            <p className="mt-2 text-[12px] text-card-body">
              {left > 0 ? `${left} to go by Saturday.` : 'Weekly goal reached.'}
            </p>
            <div className="mt-4 space-y-2.5 border-t border-card-border pt-3 text-[13px] text-ink">
              <div className="flex items-center gap-2">
                <CalendarDays className="size-4 shrink-0 text-icon-muted" strokeWidth={2} />
                {goals.interviewDate ? (
                  <span>{countdown(goals.interviewDate, goals.bank)}</span>
                ) : (
                  <button
                    type="button"
                    onClick={() => setEditing(true)}
                    className="text-left underline decoration-card-border-hover underline-offset-4 transition-colors hover:decoration-ink"
                  >
                    Add your interview: role, bank and date
                  </button>
                )}
              </div>
              <PlanLine />
            </div>
          </>
        )}
      </div>
    </Panel>
  )
}

function countdown(date: string, bank: string) {
  const days = daysUntil(date)
  const [y, m, d] = date.split('-').map(Number)
  const when = new Date(y, m - 1, d).toLocaleDateString('en-US', {
    weekday: 'short',
    month: 'short',
    day: 'numeric',
  })
  const at = bank ? ` at ${bank}` : ''
  if (days > 1) return `Interview${at} in ${days} days · ${when}`
  if (days === 1) return `Interview${at} tomorrow · ${when}`
  if (days === 0) return 'Interview today. Good luck.'
  return `Your interview on ${when} has passed. Update the date.`
}

// What the plan is tailored to (the role, which is the app's one role setting, and the bank), then
// the date and the weekly goal: a two-column grid of equal fields (one column when the card is narrow), with
// Cancel and Save under it on the right. Selects look like the role picker's.
function GoalsForm({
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
      <div className="mt-5 flex justify-end gap-2">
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
function Field({ label, hint, children }: { label: string; hint?: string; children: ReactNode }) {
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

// A select drawn like the role picker's: no native arrow, a muted chevron in its place.
function Select(props: ComponentProps<'select'>) {
  return (
    <span className="relative block">
      <select {...props} className={cn(FIELD, 'cursor-pointer appearance-none truncate pr-9')} />
      <ChevronDown
        className="pointer-events-none absolute top-1/2 right-3 size-4 -translate-y-1/2 text-icon-muted"
        strokeWidth={1.75}
        aria-hidden="true"
      />
    </span>
  )
}

const mockScore = (m: MockInterview) => {
  const scores = m.rounds.flatMap((r) => r.answers.map((a) => a.score))
  return scores.length ? scores.reduce((a, b) => a + b, 0) / scores.length : null
}

export function MockSummary({ progress }: { progress: Progress }) {
  const mocks = mocksByDate(progress)
  const ongoing = mocks.find((m) => !m.done)
  const latest = mocks.find((m) => m.done)
  const completed = mocks.filter((m) => m.done).length
  const score = latest ? mockScore(latest) : null
  return (
    <Panel
      id="mocks-title"
      title="Mock interviews"
      action={
        completed > 0 && (
          <span className="text-[12px] text-card-body tabular-nums">{completed} completed</span>
        )
      }
    >
      <div className="flex h-full flex-col">
        {latest ? (
          <button
            type="button"
            onClick={() => navigate(`${PAGE_PATH['mock-interviews']}/${latest.id}`)}
            className="-mx-2 rounded-lg px-2 py-1 text-left transition-colors hover:bg-row"
          >
            <span className="block text-[12px] text-card-body">
              Latest · {relative(latest.updatedAt)}
            </span>
            <span className="mt-0.5 block text-[13.5px] font-medium text-ink-strong">
              {mockTitle(latest)}
            </span>
            <span className="mt-1 block text-[13px] text-card-body">
              <span className="text-[20px] leading-7 font-semibold text-ink-strong">
                {score === null ? '—' : score.toFixed(1)}
              </span>
              /10 average
            </span>
          </button>
        ) : (
          <p className="text-[13px] text-card-body">
            A realistic interview for your role, with feedback at the end.
          </p>
        )}
        <div className="mt-auto pt-4">
          <button
            type="button"
            onClick={() =>
              navigate(`${PAGE_PATH['mock-interviews']}/${ongoing ? ongoing.id : 'new'}`)
            }
            className={cn(secondaryButton, 'w-full gap-2 font-medium text-ink-strong')}
          >
            {ongoing ? 'Resume your mock interview' : 'Start a mock interview'}
            <ArrowRight className="size-4" strokeWidth={2} />
          </button>
        </div>
      </div>
    </Panel>
  )
}

function relative(t: number) {
  const days = -daysUntil(dayKey(t))
  if (days <= 0) return 'Today'
  if (days === 1) return 'Yesterday'
  if (days < 7) return `${days} days ago`
  return new Date(t).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })
}
