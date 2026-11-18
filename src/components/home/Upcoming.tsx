import { CalendarStarIcon } from '@phosphor-icons/react'
import { Plus } from 'lucide-react'
import { useRef, useState } from 'react'
import { flushSync } from 'react-dom'
import { Field, Input, Panel, Select } from '@/components/report/Dashboard'
import { PlanLine } from '@/components/report/StudyPlan'
import { StarIcon } from '@/components/questions/MetaIcons'
import { primaryButton, quietButton } from '@/components/shared/buttons'
import { PROGRAMS, STAGES } from '@/data/applications'
import { firmKey } from '@/data/firms'
import { saveGoals } from '@/data/plan'
import type { Progress } from '@/data/progress'
import {
  MAX_FIRM,
  removeApplication,
  saveApplication,
  useBanks,
  type Application,
} from '@/lib/applicationDates'
import { daysUntil, MAX_BANK, useGoals } from '@/lib/goals'
import { exit, useHeightShift } from '@/lib/motion'
import { useRole } from '@/lib/role'
import { navigate } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { cn } from '@/lib/utils'
import { HOME_ROW, HOME_ROWS } from './row'

// Upcoming, on Home, in the order that matters: interviews (the one the study plan works toward,
// with the bank, the day, the countdown and the plan under it; then the banks the Applications
// tracker has at an interview stage), then the banks opening, then those closing, each soonest
// first, the starred with no date after. Every date is added and edited in one small form: what
// (Interview, Opens, Closes), when, and the firm; an interview sets the study plan's, the others
// go in the tracker. Without an interview its row is the cyan words to add one, and with no banks
// the list sends the student to the tracker to star some.

const day = (date: string, weekday = false) => {
  const [y, m, d] = date.split('-').map(Number)
  return new Date(y, m - 1, d).toLocaleDateString('en-US', {
    ...(weekday ? { weekday: 'short' } : {}),
    month: 'short',
    day: 'numeric',
  })
}
const countdown = (n: number) => (n === 0 ? 'Today' : n === 1 ? 'Tomorrow' : `${n} days`)
// A row of the list: its words (the interview's with an icon), the whole row the button
const ROW = HOME_ROW
const ROW_ICON = 'size-4.5 shrink-0 text-icon-muted'
// A row in the scrolling list: its focus ring inside, where the list's edge would cut it off
const LIST_ROW = `${ROW} focus-visible:-outline-offset-2!`
// Dates listed on Home; the rest are in Applications
const SHOWN = 3

// What the date form holds: the interview (id INTERVIEW), a tracker date (its id), or a new one.
type Kind = 'interview' | Application['kind']
type Draft = { id?: string; kind: Kind; firm: string; date: string }
const INTERVIEW = 'interview'

export function Upcoming({ progress, className }: { progress: Progress; className?: string }) {
  const goals = useGoals()
  const role = useRole()
  const banks = useBanks()
  const [form, setForm] = useState<Draft | null>(null)
  // What opened the form, for focus to go back to
  const back = useRef<HTMLElement | null>(null)
  // The card's body keeps its height while the form is open, so the weekly goal under it doesn't
  // move; only a form taller than the list grows it, in one ease (useHeightShift)
  const body = useHeightShift<HTMLDivElement>(form)
  const [rest, setRest] = useState(0)
  // The card keeps its place on the page while the form is open: this box holds the height the card
  // had, and the card lifts over what is under it when the form is taller, so nothing on Home moves.
  // It goes back in line once the closing ease has ended.
  const slot = useRef<HTMLDivElement>(null)
  const [held, setHeld] = useState<number | null>(null)
  const open = useRef(false)
  // Opening or closing the form, what's shown fades out first; the new one then rises in (the
  // form, enter-rise) or fades in (the list, useHeightShift) as the card eases to its height
  const swap = (change: () => void, after?: () => void) =>
    exit(body.current, () => {
      flushSync(change)
      body.current?.removeAttribute('data-closing')
      after?.()
    })
  const edit = (draft: Draft, from: HTMLElement) => {
    back.current = from
    open.current = true
    setRest(body.current?.offsetHeight ?? 0)
    // The used height, to the fraction: a rounded one would nudge the card under it
    setHeld(slot.current ? parseFloat(getComputedStyle(slot.current).height) : null)
    swap(() => setForm(draft))
  }
  const closeForm = () => {
    open.current = false
    swap(
      () => setForm(null),
      () => {
        back.current?.focus()
        const land = () => {
          if (!open.current) setHeld(null)
        }
        Promise.all((body.current?.getAnimations?.() ?? []).map((a) => a.finished)).then(land, land)
      },
    )
  }
  // The study plan's interview: the bank (optional) and the day; null clears it
  const setInterview = (bank: string, interviewDate: string | null) =>
    saveGoals(goals, { ...goals, bank, interviewDate }, role, progress)
  const interview: Draft = {
    id: INTERVIEW,
    kind: 'interview',
    firm: goals.bank,
    date: goals.interviewDate ?? '',
  }
  const days = goals.interviewDate ? daysUntil(goals.interviewDate) : null
  // A bank the tracker has at an interview stage, unless it's the interview above
  const listed = banks.filter(
    (b) => !(b.interviewing && goals.bank && firmKey(b.firm) === firmKey(goals.bank)),
  )
  return (
    <div
      ref={slot}
      style={held === null ? undefined : { height: held }}
      className={cn('relative flex min-w-0 flex-col @2xl:min-h-0', className)}
    >
      <Panel
        id="upcoming-title"
        title="Upcoming dates"
        // Three columns: the list shows the first few dates (the rest are a row away, in Applications),
        // so the card keeps the first screen's height. The scroller reaches past the fields (4px above,
        // 6px below, 8px at the sides: the rows' own reach), so focus rings and hover fills aren't cut.
        className={cn(
          'flex-1 @2xl:min-h-0 @2xl:[&>:last-child]:-mx-2 @2xl:[&>:last-child]:mt-1 @2xl:[&>:last-child]:-mb-1.5 @2xl:[&>:last-child]:min-h-0 @2xl:[&>:last-child]:overflow-y-auto @2xl:[&>:last-child]:px-2 @2xl:[&>:last-child]:pt-1 @2xl:[&>:last-child]:pb-1.5',
          held !== null && 'absolute inset-x-0 top-0 z-10 min-h-full shadow-lg @2xl:min-h-full',
        )}
        action={
          // A plus at the card's top right, like Weekly goal's pencil; while the form is open it turns
          // and fades away (inert, not removed, so focus can come back to it)
          <button
            type="button"
            onClick={(e) => edit({ kind: 'closes', firm: '', date: '' }, e.currentTarget)}
            aria-label="Add a date"
            inert={!!form}
            className={cn(
              'touch-target -mr-2 flex size-8 items-center justify-center rounded-md text-icon-muted transition-[color,background-color,opacity,rotate,scale] duration-(--motion-disclosure) ease-(--motion-ease-out) hover:bg-row hover:text-ink-strong motion-reduce:transition-none',
              form && 'scale-75 rotate-90 opacity-0',
            )}
          >
            <Plus aria-hidden="true" className="size-4.5" strokeWidth={1.75} />
          </button>
        }
      >
        <div
          ref={body}
          style={form ? { minHeight: rest } : undefined}
          // flex-auto, not flex-1: its height (which useHeightShift animates) is what it starts from
          className="fade-swap flex min-h-0 flex-auto flex-col"
        >
          {/* The form takes the card on its own, so it fits without scrolling */}
          <div hidden={!!form}>
            {days !== null && days >= 0 ? (
              <div className="rounded-lg border border-card-border">
                {/* The card opens the interview in the form; the plan row under it has its own way in */}
                <button
                  type="button"
                  onClick={(e) => edit(interview, e.currentTarget)}
                  className="flex min-h-11 w-full items-center gap-3 rounded-t-lg px-4 py-3 text-left transition-colors hover:bg-row"
                >
                  <CalendarStarIcon
                    aria-hidden="true"
                    size={28}
                    weight="duotone"
                    className="shrink-0 text-accent-blue"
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
                  <span className="sr-only">, edit</span>
                </button>
                <div className="border-t border-card-border">
                  <PlanLine />
                </div>
              </div>
            ) : (
              // No interview yet, or it has passed: one row, like the application dates'
              <div className="-mx-2">
                <button
                  type="button"
                  onClick={(e) =>
                    edit(
                      days === null ? { kind: 'interview', firm: '', date: '' } : interview,
                      e.currentTarget,
                    )
                  }
                  className={ROW}
                >
                  <CalendarStarIcon
                    aria-hidden="true"
                    size={28}
                    weight="duotone"
                    className="-my-1 shrink-0 text-accent-blue"
                  />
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
          <div className={cn('flex min-h-0 flex-1 flex-col', !form && 'mt-2')}>
            {form ? (
              <DateForm
                draft={form}
                onSave={(next) => {
                  // Moving a date between the interview and the tracker clears where it was
                  if (form.id === INTERVIEW && next.kind !== 'interview') setInterview('', null)
                  if (form.id && form.id !== INTERVIEW && next.kind === 'interview')
                    removeApplication(form.id)
                  if (next.kind === 'interview')
                    setInterview(next.firm.trim().slice(0, MAX_BANK), next.date)
                  else
                    saveApplication({
                      id: form.id === INTERVIEW ? undefined : form.id,
                      firm: next.firm,
                      kind: next.kind,
                      date: next.date,
                    })
                  closeForm()
                }}
                onDelete={() => {
                  if (form.id === INTERVIEW) setInterview('', null)
                  else if (form.id) removeApplication(form.id)
                  closeForm()
                }}
                onCancel={closeForm}
              />
            ) : (
              <ul
                aria-label="Application dates"
                className={cn(HOME_ROWS, 'min-h-0 overflow-y-auto')}
              >
                {listed.slice(0, SHOWN).map((b) => {
                  // The program only tells two entries of one bank apart
                  const twice = banks.filter((x) => firmKey(x.firm) === firmKey(b.firm)).length > 1
                  return (
                    <li key={b.id}>
                      <button
                        type="button"
                        // An interview stage asks for the interview's day; a date opens to edit; with
                        // none ahead, the form adds one
                        onClick={(e) =>
                          edit(
                            b.interviewing
                              ? { kind: 'interview', firm: b.firm, date: '' }
                              : (b.next ?? {
                                  id: `${b.id}:closes`,
                                  firm: b.firm,
                                  kind: 'closes',
                                  date: '',
                                }),
                            e.currentTarget,
                          )
                        }
                        className={LIST_ROW}
                      >
                        {/* The bank, then its interview stage or its date; how long until sits at
                          the right, in step down the list, strong within a week. The interview
                          above keeps the one icon */}
                        <span className="min-w-0 flex-1">
                          <span className="block text-[14px] font-medium break-words text-ink-strong">
                            {b.firm}
                            {twice && ` · ${PROGRAMS.find((p) => p.id === b.program)?.label}`}
                          </span>
                          {(b.interviewing || b.next || b.open) && (
                            <span
                              className={cn(
                                'block text-[13px] leading-[18px]',
                                b.interviewing ? 'font-medium text-brand' : 'text-card-body',
                              )}
                            >
                              {b.interviewing
                                ? STAGES.find((x) => x.id === b.interviewing)?.label
                                : b.next
                                  ? `${b.next.kind === 'opens' ? 'Opens' : 'Closes'} ${day(b.next.date)}`
                                  : 'Open'}
                            </span>
                          )}
                        </span>
                        {!b.interviewing && b.next && (
                          <span
                            className={cn(
                              'date-pill shrink-0 whitespace-nowrap tabular-nums',
                              daysUntil(b.next.date) <= 7 && 'date-pill-soon',
                            )}
                          >
                            {countdown(daysUntil(b.next.date))}
                          </span>
                        )}
                      </button>
                    </li>
                  )
                })}
                {listed.length > SHOWN && (
                  <li>
                    <button
                      type="button"
                      onClick={() => navigate(PAGE_PATH.applications)}
                      className={LIST_ROW}
                    >
                      <span className="text-[14px] font-medium text-brand">
                        {listed.length - SHOWN} more in Applications
                      </span>
                    </button>
                  </li>
                )}
                {listed.length === 0 && (
                  <li>
                    <button
                      type="button"
                      onClick={() => navigate(PAGE_PATH.applications)}
                      className={LIST_ROW}
                    >
                      <StarIcon aria-hidden="true" className={ROW_ICON} />
                      <span className="text-[14px] font-medium text-brand">
                        Star banks to follow
                      </span>
                    </button>
                  </li>
                )}
              </ul>
            )}
          </div>
        </div>
      </Panel>
    </div>
  )
}

// Today in the date field's format, so a past day can't be picked.
const today = () => {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

// One date to add or edit: the firm (optional for an interview), then what and when side by side;
// Delete once it's saved, then Cancel and Save on the right, at the card's foot. Small enough to
// fit the card.
function DateForm({
  draft,
  onSave,
  onDelete,
  onCancel,
}: {
  draft: Draft
  onSave: (next: Draft) => void
  onDelete: () => void
  onCancel: () => void
}) {
  const [firm, setFirm] = useState(draft.firm)
  const [kind, setKind] = useState<Kind>(draft.kind)
  const [date, setDate] = useState(draft.date)
  const saved = !!draft.id && !!draft.date
  return (
    <form
      aria-label={saved ? `Edit ${draft.firm || 'your interview'}` : 'Add a date'}
      onSubmit={(e) => {
        e.preventDefault()
        onSave({ kind, firm, date })
      }}
      onKeyDown={(e) => {
        if (e.key !== 'Escape') return
        e.preventDefault()
        onCancel()
      }}
      className="enter-rise @container flex flex-1 flex-col"
    >
      <Field label="Firm">
        <Input
          type="text"
          // A name, not just spaces; an interview's bank may stay blank
          required={kind !== 'interview'}
          pattern=".*\S.*"
          autoFocus
          value={firm}
          maxLength={MAX_FIRM}
          autoComplete="organization"
          placeholder={kind === 'interview' ? 'Optional' : 'e.g. Evercore'}
          onChange={(e) => setFirm(e.target.value)}
        />
      </Field>
      {/* Side by side where both fit whole; in the narrow rail the day goes under, so it is never cut */}
      <div className="mt-3 grid gap-3 @[17rem]:grid-cols-2">
        <Field label="What">
          <Select value={kind} onChange={(e) => setKind(e.target.value as Kind)}>
            <option value="interview">Interview</option>
            <option value="opens">Opens</option>
            <option value="closes">Closes</option>
          </Select>
        </Field>
        <Field label="When">
          <Input
            type="date"
            required
            min={today()}
            value={date}
            onChange={(e) => setDate(e.target.value)}
          />
        </Field>
      </div>
      {/* At the card's foot, where the list ended */}
      <div className="mt-auto flex items-center gap-2 pt-4">
        {saved && (
          <button type="button" onClick={onDelete} className={cn(quietButton, 'min-h-11 px-4')}>
            Delete
          </button>
        )}
        <span className="flex-1" />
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
