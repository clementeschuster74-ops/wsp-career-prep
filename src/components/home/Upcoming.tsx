import { CalendarClock, Landmark, Plus } from 'lucide-react'
import { useRef, useState } from 'react'
import { flushSync } from 'react-dom'
import { Field, GoalsForm, Input, Panel, Select } from '@/components/report/Dashboard'
import { useGoalsEditor } from '@/lib/goalsEditor'
import { PlanLine } from '@/components/report/StudyPlan'
import { primaryButton, quietButton, secondaryButton } from '@/components/shared/buttons'
import type { Progress } from '@/data/progress'
import {
  ahead,
  MAX_FIRM,
  removeApplication,
  saveApplication,
  useApplications,
  type Application,
} from '@/lib/applicationDates'
import { daysUntil, useGoals } from '@/lib/goals'
import { useHeightShift } from '@/lib/motion'
import { useRole } from '@/lib/role'
import { cn } from '@/lib/utils'

// Upcoming, on Home: the interview first (the bank, the day and the countdown, with the study plan
// under it), then the application dates still ahead, soonest first. Each date opens to edit or
// delete; the interview opens the goals form, as the weekly goal's Edit does.

const day = (date: string, weekday = false) => {
  const [y, m, d] = date.split('-').map(Number)
  return new Date(y, m - 1, d).toLocaleDateString('en-US', {
    ...(weekday ? { weekday: 'short' } : {}),
    month: 'short',
    day: 'numeric',
  })
}
const countdown = (n: number) => (n === 0 ? 'Today' : n === 1 ? 'Tomorrow' : `${n} days`)
const link = 'flex items-center gap-1 text-[12.5px] font-medium text-brand hover:underline'

export function Upcoming({ progress, className }: { progress: Progress; className?: string }) {
  const goals = useGoals()
  const role = useRole()
  const { editing, open, close, save, opener, body } = useGoalsEditor(progress)
  const apps = ahead(useApplications())
  // The application being added ('new') or edited, else none
  const [form, setForm] = useState<Application | 'new' | null>(null)
  const adder = useRef<HTMLButtonElement>(null)
  const formBody = useHeightShift<HTMLDivElement>(form)
  const closeForm = () => {
    flushSync(() => setForm(null))
    adder.current?.focus()
  }
  const days = goals.interviewDate ? daysUntil(goals.interviewDate) : null
  return (
    <Panel
      id="upcoming-title"
      title="Upcoming"
      className={className}
      action={
        apps.length > 0 &&
        !form && (
          <button ref={adder} type="button" onClick={() => setForm('new')} className={link}>
            <Plus aria-hidden="true" className="size-3.5" strokeWidth={2} />
            Add a date
          </button>
        )
      }
    >
      <div ref={body}>
        {editing ? (
          <GoalsForm onSave={save} onCancel={close} />
        ) : days !== null && days >= 0 ? (
          <div className="rounded-xl border border-card-border px-4 py-3">
            <div className="flex items-center gap-3">
              <Landmark
                aria-hidden="true"
                className="size-5.5 shrink-0 text-icon-muted"
                strokeWidth={1.75}
              />
              <span className="min-w-0 flex-1">
                <span className="block text-[17px] leading-snug font-semibold tracking-tight break-words text-ink-strong">
                  {goals.bank || 'Your interview'}
                </span>
                <span className="block text-[12.5px] text-card-body">
                  Interview · {day(goals.interviewDate!, true)} · {role}
                </span>
              </span>
              <span className="shrink-0 text-[12.5px] whitespace-nowrap text-card-body">
                {days > 1 ? (
                  <>
                    <span className="text-[26px] leading-7 font-bold text-ink-strong tabular-nums">
                      {days}
                    </span>{' '}
                    days
                  </>
                ) : (
                  <span className="text-[15px] font-semibold text-ink-strong">
                    {countdown(days)}
                  </span>
                )}
              </span>
            </div>
            <div className="mt-2.5 flex items-center gap-2 border-t border-card-border pt-2 text-[12.5px] text-ink">
              <div className="min-w-0 flex-1">
                <PlanLine />
              </div>
              <button ref={opener} type="button" onClick={open} className={quietButton}>
                Edit
              </button>
            </div>
          </div>
        ) : (
          <div className="flex flex-col items-start gap-2 rounded-xl border border-card-border px-4 py-3">
            <h3 className="flex items-center gap-3 text-[16px] leading-snug font-semibold text-ink-strong">
              <Landmark
                aria-hidden="true"
                className="size-5.5 shrink-0 text-icon-muted"
                strokeWidth={1.75}
              />
              {days === null
                ? 'When is your interview?'
                : `Your interview on ${day(goals.interviewDate!)} has passed`}
            </h3>
            <p className="text-[12.5px] text-card-body">
              Add the bank and date, and your plan works back from it week by week.
            </p>
            <button ref={opener} type="button" onClick={open} className={secondaryButton}>
              <Plus aria-hidden="true" className="size-3.5" strokeWidth={2} />
              {days === null ? 'Add your interview' : 'Update the date'}
            </button>
          </div>
        )}
      </div>
      <div ref={formBody} className="mt-2">
        {form ? (
          <ApplicationForm app={form === 'new' ? undefined : form} onDone={closeForm} />
        ) : (
          <ul aria-label="Application dates" className="-mx-2">
            {apps.map((a) => (
              <li key={a.id}>
                <button
                  type="button"
                  onClick={() => setForm(a)}
                  className="flex min-h-11 w-full items-center gap-3 rounded-lg px-2 py-1.5 text-left transition-colors hover:bg-row"
                >
                  <CalendarClock
                    aria-hidden="true"
                    className="size-4.5 shrink-0 text-icon-muted"
                    strokeWidth={1.75}
                  />
                  <span className="min-w-0 flex-1 text-[12.5px] text-card-body">
                    <span className="text-[13.5px] font-medium break-words text-ink-strong">
                      {a.firm}
                    </span>
                    {` · ${a.kind === 'opens' ? 'Opens' : 'Closes'} ${day(a.date)}`}
                  </span>
                  <span className="shrink-0 text-[12.5px] whitespace-nowrap text-card-body tabular-nums">
                    {countdown(daysUntil(a.date))}
                  </span>
                </button>
              </li>
            ))}
            {apps.length === 0 && (
              <li>
                <button
                  ref={adder}
                  type="button"
                  onClick={() => setForm('new')}
                  className="flex min-h-11 w-full items-center gap-3 rounded-lg px-2 py-1.5 text-left transition-colors hover:bg-row"
                >
                  <CalendarClock
                    aria-hidden="true"
                    className="size-4.5 shrink-0 text-icon-muted"
                    strokeWidth={1.75}
                  />
                  <span className="min-w-0 flex-1 text-[12.5px] text-card-body">
                    <span className="text-[13.5px] font-medium text-ink-strong">
                      Add an application date
                    </span>
                    {' · when it opens or closes'}
                  </span>
                </button>
              </li>
            )}
          </ul>
        )}
      </div>
    </Panel>
  )
}

// Today in the date field's format, so a past day can't be picked.
const today = () => {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

// An application date to add or edit: the firm, whether applications open or close, and the day;
// Delete once it's saved, then Cancel and Save on the right.
function ApplicationForm({ app, onDone }: { app?: Application; onDone: () => void }) {
  const [firm, setFirm] = useState(app?.firm ?? '')
  const [kind, setKind] = useState<Application['kind']>(app?.kind ?? 'closes')
  const [date, setDate] = useState(app?.date ?? '')
  return (
    <form
      aria-label={app ? `Edit ${app.firm}` : 'Add an application date'}
      onSubmit={(e) => {
        e.preventDefault()
        saveApplication({ id: app?.id, firm, kind, date })
        onDone()
      }}
      onKeyDown={(e) => {
        if (e.key !== 'Escape') return
        e.preventDefault()
        onDone()
      }}
      className="@container"
    >
      <div className="grid gap-3 @[440px]:grid-cols-2">
        <Field label="Firm">
          <Input
            type="text"
            required
            // A name, not just spaces
            pattern=".*\S.*"
            autoFocus
            value={firm}
            maxLength={MAX_FIRM}
            autoComplete="organization"
            placeholder="e.g. Evercore"
            onChange={(e) => setFirm(e.target.value)}
          />
        </Field>
        <Field label="Applications">
          <Select value={kind} onChange={(e) => setKind(e.target.value as Application['kind'])}>
            <option value="closes">Close</option>
            <option value="opens">Open</option>
          </Select>
        </Field>
        <Field label="Date">
          <Input
            type="date"
            required
            min={today()}
            value={date}
            onChange={(e) => setDate(e.target.value)}
          />
        </Field>
      </div>
      <div className="mt-4 flex items-center gap-2">
        {app && (
          <button
            type="button"
            onClick={() => {
              removeApplication(app.id)
              onDone()
            }}
            className={cn(quietButton, 'min-h-11 px-4')}
          >
            Delete
          </button>
        )}
        <span className="flex-1" />
        <button type="button" onClick={onDone} className={cn(quietButton, 'min-h-11 px-4')}>
          Cancel
        </button>
        <button type="submit" className={cn(primaryButton, 'min-h-11 px-5')}>
          Save
        </button>
      </div>
    </form>
  )
}
