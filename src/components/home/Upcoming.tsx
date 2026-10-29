import { Landmark, Plus } from 'lucide-react'
import { useRef, useState } from 'react'
import { flushSync } from 'react-dom'
import { Field, GoalsForm, Input, Panel, Select } from '@/components/report/Dashboard'
import { useGoalsEditor } from '@/lib/goalsEditor'
import { PlanLine } from '@/components/report/StudyPlan'
import { StarIcon } from '@/components/questions/MetaIcons'
import { primaryButton, quietButton } from '@/components/shared/buttons'
import { PROGRAMS } from '@/data/applications'
import { firmKey } from '@/data/firms'
import type { Progress } from '@/data/progress'
import {
  MAX_FIRM,
  removeApplication,
  saveApplication,
  useBanks,
  type Application,
} from '@/lib/applicationDates'
import { daysUntil, useGoals } from '@/lib/goals'
import { useHeightShift } from '@/lib/motion'
import { navigate } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { cn } from '@/lib/utils'

// Upcoming, on Home: the interview first (the bank, the day and the countdown, with the study plan
// under it), then the banks the student stars in the Applications tracker and any other with a
// date still ahead: the bank and when it opens or closes, soonest first, the starred with no date
// after. Each opens to edit or delete its date; the interview card opens the goals form, as the
// weekly goal's pencil does. Without an interview the row is just the cyan words to add one, and
// with no banks it sends the student to the tracker to star some.

const day = (date: string, weekday = false) => {
  const [y, m, d] = date.split('-').map(Number)
  return new Date(y, m - 1, d).toLocaleDateString('en-US', {
    ...(weekday ? { weekday: 'short' } : {}),
    month: 'short',
    day: 'numeric',
  })
}
const countdown = (n: number) => (n === 0 ? 'Today' : n === 1 ? 'Tomorrow' : `${n} days`)
// A row of the list: an icon and its words, the whole row the button
const ROW =
  'flex min-h-11 w-full items-center gap-3 rounded-lg px-2 py-1.5 text-left transition-colors hover:bg-row'
const ROW_ICON = 'size-4.5 shrink-0 text-icon-muted'
// A row in the scrolling list: its focus ring inside, where the list's edge would cut it off
const LIST_ROW = `${ROW} focus-visible:-outline-offset-2!`

export function Upcoming({ progress, className }: { progress: Progress; className?: string }) {
  const goals = useGoals()
  const { editing, open, close, save, opener, body } = useGoalsEditor(progress)
  const banks = useBanks()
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
      title="Upcoming dates"
      // Three columns: the card takes what the weekly goal leaves, so many banks scroll in their
      // list and an open form scrolls in the card, instead of pushing the first screen past the
      // window. The scroller reaches 4px past the fields, so their focus rings aren't cut.
      className={cn(
        '@2xl:min-h-0 @2xl:[&>:last-child]:-m-1 @2xl:[&>:last-child]:mt-1 @2xl:[&>:last-child]:min-h-0 @2xl:[&>:last-child]:overflow-y-auto @2xl:[&>:last-child]:p-1',
        className,
      )}
      action={
        !form && (
          // A plus at the card's top right, like Weekly goal's pencil
          <button
            ref={adder}
            type="button"
            onClick={() => setForm('new')}
            aria-label="Add a date"
            className="touch-target -mr-2 flex size-8 items-center justify-center rounded-md text-icon-muted transition-colors hover:bg-row hover:text-ink-strong"
          >
            <Plus aria-hidden="true" className="size-4.5" strokeWidth={1.75} />
          </button>
        )
      }
    >
      <div ref={body}>
        {editing ? (
          <GoalsForm onSave={save} onCancel={close} />
        ) : days !== null && days >= 0 ? (
          <div className="rounded-xl border border-card-border">
            {/* The card opens the goals form; the plan row under it has its own way in */}
            <button
              ref={opener}
              type="button"
              onClick={open}
              className="flex min-h-11 w-full items-center gap-3 rounded-t-[11px] px-4 py-3 text-left transition-colors hover:bg-row"
            >
              <Landmark
                aria-hidden="true"
                className="size-5.5 shrink-0 text-icon-muted"
                strokeWidth={1.75}
              />
              <span className="min-w-0 flex-1">
                <span className="block text-[17px] leading-snug font-semibold tracking-tight break-words text-ink-strong">
                  {goals.bank || 'Your interview'}
                </span>
                <span className="block text-[13.5px] text-card-body">
                  {day(goals.interviewDate!, true)}
                </span>
              </span>
              <span className="shrink-0 text-[13.5px] whitespace-nowrap text-card-body">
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
              <span className="sr-only">, edit goals</span>
            </button>
            <div className="border-t border-card-border">
              <PlanLine />
            </div>
          </div>
        ) : (
          // No interview yet, or it has passed: one row, like the application dates'
          <div className="-mx-2">
            <button ref={opener} type="button" onClick={open} className={ROW}>
              <Landmark aria-hidden="true" className={ROW_ICON} strokeWidth={1.75} />
              {days === null ? (
                <span className="text-[14px] font-medium text-brand">Add your interview</span>
              ) : (
                <span className="min-w-0 flex-1">
                  <span className="block text-[14px] font-medium break-words text-ink-strong">
                    Your interview on {day(goals.interviewDate!)} has passed
                  </span>
                  <span className="block text-[13.5px] font-medium text-brand">
                    Update the date
                  </span>
                </span>
              )}
            </button>
          </div>
        )}
      </div>
      <div ref={formBody} className="mt-2 flex min-h-0 flex-col">
        {form ? (
          <ApplicationForm app={form === 'new' ? undefined : form} onDone={closeForm} />
        ) : (
          <ul aria-label="Application dates" className="-mx-2 min-h-0 overflow-y-auto">
            {banks.map((b) => {
              // The program only tells two entries of one bank apart
              const twice = banks.filter((x) => firmKey(x.firm) === firmKey(b.firm)).length > 1
              return (
                <li key={b.id}>
                  <button
                    type="button"
                    // With no date ahead the form adds one
                    onClick={() =>
                      setForm(
                        b.next ?? { id: `${b.id}:closes`, firm: b.firm, kind: 'closes', date: '' },
                      )
                    }
                    className={LIST_ROW}
                  >
                    <Landmark aria-hidden="true" className={ROW_ICON} strokeWidth={1.75} />
                    {/* The bank, then when and how long until, the row's width for each */}
                    <span className="min-w-0 flex-1">
                      <span className="block text-[14px] font-medium break-words text-ink-strong">
                        {b.firm}
                        {twice && ` · ${PROGRAMS.find((p) => p.id === b.program)?.label}`}
                      </span>
                      {(b.next || b.open) && (
                        <span className="block text-[13.5px] text-card-body tabular-nums">
                          {b.next
                            ? `${b.next.kind === 'opens' ? 'Opens' : 'Closes'} ${day(b.next.date)} · ${countdown(daysUntil(b.next.date))}`
                            : 'Open'}
                        </span>
                      )}
                    </span>
                  </button>
                </li>
              )
            })}
            {banks.length === 0 && (
              <li>
                <button
                  type="button"
                  onClick={() => navigate(PAGE_PATH.applications)}
                  className={LIST_ROW}
                >
                  <StarIcon aria-hidden="true" className={ROW_ICON} />
                  <span className="text-[14px] font-medium text-brand">Star banks to follow</span>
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
      {/* Kept in sight while the fields scroll under it, on a short window */}
      <div className="sticky -bottom-1 mt-1 flex items-center gap-2 bg-surface pt-3 pb-1">
        {app?.date && (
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
