import { useId, useState } from 'react'
import { FirmField } from './FirmField'
import { DialogCard } from '@/components/shared/Modal'
import { brandButton, quietButton } from '@/components/shared/buttons'
import {
  cleanLink,
  COVER_LETTER,
  dayLabel,
  FIELD_LIMITS,
  PROGRAMS,
  saveApplication,
  STAGES,
  type Application,
  type CoverLetter,
  type ProgramId,
  type Stage,
} from '@/data/applications'
import { firmKey } from '@/data/firms'
import { useFirmContacts } from '@/data/networking'
import { navigate } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { cn } from '@/lib/utils'

const DATES = [
  ['opens', 'Opens'],
  ['closes', 'Closes'],
  ['lastYear', 'Last year opened'],
  ['applied', 'Applied on'],
] as const

// Add application, or one application's details (a listed firm the student hasn't tracked yet
// opens with its name and the open tab's program filled in): the firm, program and status, the
// posting, the dates, latest stage, locations and cover letter they've found, and notes. Remove is
// here too, for one already saved.
export function ApplicationDialog({
  app,
  firm: listed = '',
  program: tab,
  onClose,
  onRemove,
}: {
  app?: Application
  firm?: string
  program: ProgramId
  onClose: () => void
  onRemove?: () => void
}) {
  const [firm, setFirm] = useState(app?.firm ?? listed)
  const [program, setProgram] = useState<ProgramId>(app?.program ?? tab)
  const [role, setRole] = useState(app?.role ?? '')
  // A listed firm opens as its row shows it (Not applied); Add application assumes it's in.
  const [stage, setStage] = useState<Stage>(app?.stage ?? (listed ? 'not-applied' : 'applied'))
  const [dates, setDates] = useState({
    opens: app?.opens ?? '',
    closes: app?.closes ?? '',
    lastYear: app?.lastYear ?? '',
    applied: app?.applied ?? '',
  })
  const [latest, setLatest] = useState(app?.latest ?? '')
  const [locations, setLocations] = useState(app?.locations ?? '')
  const [coverLetter, setCoverLetter] = useState<CoverLetter>(app?.coverLetter ?? '')
  const [link, setLink] = useState(app?.link ?? '')
  const [notes, setNotes] = useState(app?.notes ?? '')
  const [errors, setErrors] = useState<Partial<Record<'firm' | 'link' | 'save', string>>>({})
  const id = useId()
  const people = useFirmContacts().get(firmKey(firm)) ?? []

  const save = () => {
    const found = {
      ...(!firm.trim() && { firm: 'Write the firm’s name.' }),
      ...(cleanLink(link) === null && {
        link: 'Paste the posting’s web address, like careers.example.com/analyst.',
      }),
    }
    setErrors(found)
    const first = Object.keys(found)[0]
    if (first) return document.getElementById(`${id}-${first}`)?.focus()
    const saved = saveApplication({
      id: app?.id,
      firm,
      program,
      role,
      stage,
      opens: dates.opens || null,
      closes: dates.closes || null,
      lastYear: dates.lastYear || null,
      applied: dates.applied || null,
      latest,
      locations,
      coverLetter,
      link,
      notes,
    })
    if (saved) onClose()
    else setErrors({ save: `You can track up to ${FIELD_LIMITS.count} applications.` })
  }
  const edit = (key: keyof typeof errors, set: (v: string) => void, value: string) => {
    set(value)
    setErrors(({ [key]: _gone, save: _full, ...rest }) => rest)
  }

  const field =
    'mt-1.5 block min-h-11 w-full rounded-lg border bg-surface px-3 py-2 text-[14px] leading-normal text-ink placeholder:text-placeholder'
  const border = (bad?: string) => (bad ? 'border-weak' : 'border-control-border')
  const label = 'block text-[13px] font-semibold text-ink-strong'
  const pair = 'grid grid-cols-2 gap-3 max-[460px]:grid-cols-1'
  const optional = <span className="font-normal text-muted">(optional)</span>
  const error = (key: keyof typeof errors) =>
    errors[key] && (
      <p id={`${id}-${key}-error`} className="mt-1.5 text-[12.5px] text-weak">
        {errors[key]}
      </p>
    )
  const described = (key: keyof typeof errors) => ({
    'aria-invalid': !!errors[key],
    'aria-describedby': errors[key] ? `${id}-${key}-error` : undefined,
  })

  return (
    <DialogCard
      title={app?.firm ?? (listed || 'Add application')}
      width={560}
      noValidate
      onSubmit={save}
      onClose={onClose}
    >
      <div className="mt-3 space-y-4">
        <div className={pair}>
          <div>
            <label htmlFor={`${id}-firm`} className={label}>
              Firm
            </label>
            <FirmField
              id={`${id}-firm`}
              value={firm}
              maxLength={FIELD_LIMITS.firm}
              placeholder="Goldman Sachs"
              onChange={(v) => edit('firm', setFirm, v)}
              {...described('firm')}
              className={cn(field, border(errors.firm))}
            />
            {error('firm')}
          </div>
          <div>
            <label htmlFor={`${id}-stage`} className={label}>
              My status
            </label>
            <select
              id={`${id}-stage`}
              value={stage}
              onChange={(e) => setStage(e.target.value as Stage)}
              className={cn(field, border())}
            >
              {STAGES.map((s) => (
                <option key={s.id} value={s.id}>
                  {s.label}
                </option>
              ))}
            </select>
          </div>
        </div>
        <div className={pair}>
          <div>
            <label htmlFor={`${id}-program`} className={label}>
              Recruiting for
            </label>
            <select
              id={`${id}-program`}
              value={program}
              onChange={(e) => setProgram(e.target.value as ProgramId)}
              className={cn(field, border())}
            >
              {PROGRAMS.map((p) => (
                <option key={p.id} value={p.id}>
                  {p.label}
                </option>
              ))}
            </select>
          </div>
          <div>
            <label htmlFor={`${id}-role`} className={label}>
              Program name {optional}
            </label>
            <input
              id={`${id}-role`}
              value={role}
              maxLength={FIELD_LIMITS.role}
              placeholder="Investment Banking Analyst"
              onChange={(e) => setRole(e.target.value)}
              className={cn(field, border())}
            />
          </div>
        </div>
        <div>
          <label htmlFor={`${id}-link`} className={label}>
            Posting link {optional}
          </label>
          <input
            id={`${id}-link`}
            type="url"
            inputMode="url"
            value={link}
            maxLength={FIELD_LIMITS.link}
            placeholder="https://"
            onChange={(e) => edit('link', setLink, e.target.value)}
            {...described('link')}
            className={cn(field, border(errors.link))}
          />
          {error('link')}
        </div>
        <div className={pair}>
          {DATES.map(([key, name]) => (
            <div key={key}>
              <label htmlFor={`${id}-${key}`} className={label}>
                {name} {optional}
              </label>
              <input
                id={`${id}-${key}`}
                type="date"
                value={dates[key]}
                onChange={(e) => setDates((d) => ({ ...d, [key]: e.target.value }))}
                className={cn(field, border())}
              />
            </div>
          ))}
        </div>
        <div>
          <label htmlFor={`${id}-latest`} className={label}>
            Latest stage {optional}
          </label>
          <input
            id={`${id}-latest`}
            value={latest}
            maxLength={FIELD_LIMITS.latest}
            placeholder="First-round interviews"
            aria-describedby={`${id}-latest-hint`}
            onChange={(e) => setLatest(e.target.value)}
            className={cn(field, border())}
          />
          <p id={`${id}-latest-hint`} className="mt-1.5 text-[12px] text-muted">
            How far the firm’s process has got this cycle.
          </p>
        </div>
        <div className={pair}>
          <div>
            <label htmlFor={`${id}-locations`} className={label}>
              Locations {optional}
            </label>
            <input
              id={`${id}-locations`}
              value={locations}
              maxLength={FIELD_LIMITS.locations}
              placeholder="New York, London"
              onChange={(e) => setLocations(e.target.value)}
              className={cn(field, border())}
            />
          </div>
          <div>
            <label htmlFor={`${id}-cover`} className={label}>
              Cover letter
            </label>
            <select
              id={`${id}-cover`}
              value={coverLetter}
              onChange={(e) => setCoverLetter(e.target.value as CoverLetter)}
              className={cn(field, border())}
            >
              <option value="">Not known</option>
              {COVER_LETTER.map((c) => (
                <option key={c.id} value={c.id}>
                  {c.label}
                </option>
              ))}
            </select>
          </div>
        </div>
        <div>
          <label htmlFor={`${id}-notes`} className={label}>
            Notes {optional}
          </label>
          <textarea
            id={`${id}-notes`}
            value={notes}
            rows={3}
            maxLength={FIELD_LIMITS.notes}
            placeholder="What the process looks like, what to prepare"
            onChange={(e) => setNotes(e.target.value)}
            className={cn('question-note', field, border())}
          />
        </div>
        {/* Who the student knows at this firm, from Networking, so the notes sit beside them. */}
        <section aria-labelledby={`${id}-people`}>
          <div className="flex items-baseline justify-between gap-3">
            <h3 id={`${id}-people`} className={label}>
              People at {firm.trim() || 'this firm'}
            </h3>
            <a
              href={PAGE_PATH.networking}
              onClick={(e) => {
                e.preventDefault()
                navigate(PAGE_PATH.networking)
              }}
              className="text-[13px] font-medium text-brand hover:underline"
            >
              Open Networking
            </a>
          </div>
          {people.length ? (
            <ul className="mt-1.5 divide-y divide-card-border rounded-lg border border-card-border">
              {people.map((p, i) => (
                <li
                  key={i}
                  className="flex flex-wrap items-baseline gap-x-2 px-3 py-2 text-[13.5px]"
                >
                  <span className="font-semibold text-ink-strong">{p.name}</span>
                  {p.role && <span className="text-card-body">{p.role}</span>}
                  <span className="ml-auto text-[12.5px] text-muted">
                    {[p.status, p.last && `last in touch ${dayLabel(p.last)}`]
                      .filter(Boolean)
                      .join(' · ')}
                  </span>
                </li>
              ))}
            </ul>
          ) : (
            <p className="mt-1 text-[13px] text-muted">
              No one here in Networking yet. Contacts you add there at this firm show up here.
            </p>
          )}
        </section>
      </div>
      <p className="mt-4 text-[12px] text-muted">Private to you and saved on this device.</p>
      {error('save')}

      <div className="mt-5 flex flex-wrap items-center justify-end gap-2">
        {app && onRemove && (
          <button
            type="button"
            onClick={onRemove}
            className={cn(quietButton, 'mr-auto min-h-11 px-4 text-[14px] font-medium text-weak')}
          >
            Remove
          </button>
        )}
        <button
          type="button"
          data-close
          className={cn(quietButton, 'min-h-11 px-4 text-[14px] font-medium text-ink')}
        >
          Cancel
        </button>
        <button
          type="submit"
          className={cn(brandButton, 'min-h-11 px-5 text-[14px] font-semibold')}
        >
          {app ? 'Save' : 'Add'}
        </button>
      </div>
    </DialogCard>
  )
}
