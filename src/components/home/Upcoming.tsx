import { Plus } from 'lucide-react'
import { useRef, useState, type ReactNode } from 'react'
import { flushSync } from 'react-dom'
import { Field, Input, Panel, Select } from '@/components/report/Dashboard'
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
import { FILL_ROW } from './HomeTiles'

// Coming up, on Home, in the order that matters: the interview the study plan works toward (its
// bank and the countdown), then the banks the Applications tracker has at an interview stage, then
// the banks opening, then those closing, each soonest first, the starred with no date after. Every date is added and edited in one small form: what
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
// The list is two columns, the firms and their pills, so every pill is as wide as the widest and
// they line up at both edges. A row is the whole row's button, a hairline between rows; the list
// sits at the top of the card.
const LIST = '-mx-2 -mb-1.5 grid grid-cols-[minmax(0,1fr)_auto] gap-x-2'
const FILL = `${FILL_ROW} col-span-2 grid grid-cols-subgrid`
const ROW =
  'group col-span-2 grid min-h-[46px] w-full grid-cols-subgrid items-center rounded-lg px-2 py-1.5 text-left transition-colors hover:bg-row'
const NAME = 'min-w-0 text-[15px] leading-5 font-semibold break-words text-ink-strong'
const ROW_ICON = 'size-4.5 shrink-0 text-icon-muted'
// Rows on Home, the interview's first; past them, a row says how many more are in Applications
const ROWS = 3
// A status: the interview stage or a date, bright within a week
function Pill({ soon, children }: { soon?: boolean; children: ReactNode }) {
  return (
    <span
      className={cn(
        'rounded-full px-2 py-[3px] text-center text-[12px] leading-[18px] font-semibold whitespace-nowrap',
        soon ? 'bg-date-soon text-on-date-soon' : 'bg-row text-ink group-hover:bg-surface',
      )}
    >
      {children}
    </span>
  )
}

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
  const banksShown = listed.slice(0, listed.length < ROWS ? ROWS - 1 : ROWS - 2)
  const more = listed.length - banksShown.length
  return (
    <div
      ref={slot}
      style={held === null ? undefined : { height: held }}
      className={cn('relative flex min-w-0 flex-col @2xl:min-h-0', className)}
    >
      <Panel
        id="upcoming-title"
        title="Coming up"
        className={cn(
          'flex-1',
          held !== null && 'absolute inset-x-0 top-0 z-10 min-h-full shadow-lg',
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
          <div className="flex min-h-0 flex-1 flex-col">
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
              <ul aria-label="Dates coming up" className={LIST}>
                <li className={FILL}>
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
                    {days === null ? (
                      <span className="text-[15px] leading-5 font-semibold text-brand">
                        Add your interview
                      </span>
                    ) : days < 0 ? (
                      // Passed: one row to update it, no pill
                      <span className="min-w-0">
                        <span className="block text-[14px] font-medium break-words text-ink-strong">
                          Your interview on {day(goals.interviewDate!)} has passed
                        </span>
                        <span className="block text-[13.5px] font-medium text-brand">
                          Update the date
                        </span>
                      </span>
                    ) : (
                      <>
                        <span className={NAME}>{goals.bank || 'Your interview'}</span>
                        <Pill soon={days <= 7}>Interview · {countdown(days)}</Pill>
                        <span className="sr-only">, {day(goals.interviewDate!, true)}, edit</span>
                      </>
                    )}
                  </button>
                </li>
                {banksShown.map((b) => {
                  // The program only tells two entries of one bank apart
                  const twice = banks.filter((x) => firmKey(x.firm) === firmKey(b.firm)).length > 1
                  return (
                    <li key={b.id} className={FILL}>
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
                        className={ROW}
                      >
                        {/* The bank, then its interview stage or its next date */}
                        <span className={NAME}>
                          {b.firm}
                          {twice && ` · ${PROGRAMS.find((p) => p.id === b.program)?.label}`}
                        </span>
                        {b.interviewing ? (
                          <Pill soon>{STAGES.find((x) => x.id === b.interviewing)?.label}</Pill>
                        ) : b.next ? (
                          <Pill soon={daysUntil(b.next.date) <= 7}>
                            {`${b.next.kind === 'opens' ? 'Opens' : 'Closes'} ${day(b.next.date)}`}
                          </Pill>
                        ) : (
                          b.open && <Pill>Open</Pill>
                        )}
                      </button>
                    </li>
                  )
                })}
                {more > 0 && (
                  <li className={FILL}>
                    <button
                      type="button"
                      onClick={() => navigate(PAGE_PATH.applications)}
                      className={ROW}
                    >
                      <span className="text-[14px] font-medium text-brand">
                        {more} more in Applications
                      </span>
                    </button>
                  </li>
                )}
                {listed.length === 0 && (
                  <li className={FILL}>
                    <button
                      type="button"
                      onClick={() => navigate(PAGE_PATH.applications)}
                      className={ROW}
                    >
                      <span className="col-span-2 flex items-center gap-3">
                        <StarIcon aria-hidden="true" className={ROW_ICON} />
                        <span className="text-[14px] font-medium text-brand">
                          Star banks to follow
                        </span>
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
