import { useId, useState } from 'react'
import { DialogCard } from '@/components/shared/Modal'
import { brandButton, quietButton } from '@/components/shared/buttons'
import {
  cleanLink,
  FIELD_LIMITS,
  saveApplication,
  STAGES,
  type Application,
  type Stage,
} from '@/data/applications'
import { ALL_FIRMS } from '@/data/firms'
import { cn } from '@/lib/utils'

// Add application, or one application's details (a listed firm the student hasn't tracked yet
// opens with its name filled in): the firm and role, where it stands, its dates, the posting and
// notes. Remove is here too, for one already saved.
export function ApplicationDialog({
  app,
  firm: listed = '',
  onClose,
  onRemove,
}: {
  app?: Application
  firm?: string
  onClose: () => void
  onRemove?: () => void
}) {
  const [firm, setFirm] = useState(app?.firm ?? listed)
  const [role, setRole] = useState(app?.role ?? '')
  // A listed firm opens as its row shows it (Not applied); Add application assumes it's in.
  const [stage, setStage] = useState<Stage>(app?.stage ?? (listed ? 'not-applied' : 'applied'))
  const [applied, setApplied] = useState(app?.applied ?? '')
  const [next, setNext] = useState(app?.next ?? '')
  const [link, setLink] = useState(app?.link ?? '')
  const [notes, setNotes] = useState(app?.notes ?? '')
  const [errors, setErrors] = useState<Partial<Record<'firm' | 'link' | 'save', string>>>({})
  const id = useId()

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
      role,
      stage,
      applied: applied || null,
      next: next || null,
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
      width={520}
      noValidate
      onSubmit={save}
      onClose={onClose}
    >
      <div className="mt-3 space-y-4">
        <div className="grid grid-cols-2 gap-3 max-[460px]:grid-cols-1">
          <div>
            <label htmlFor={`${id}-firm`} className={label}>
              Firm
            </label>
            <input
              id={`${id}-firm`}
              value={firm}
              maxLength={FIELD_LIMITS.firm}
              list={`${id}-firms`}
              autoComplete="off"
              placeholder="Goldman Sachs"
              onChange={(e) => edit('firm', setFirm, e.target.value)}
              {...described('firm')}
              className={cn(field, border(errors.firm))}
            />
            <datalist id={`${id}-firms`}>
              {ALL_FIRMS.map((f) => (
                <option key={f} value={f} />
              ))}
            </datalist>
            {error('firm')}
          </div>
          <div>
            <label htmlFor={`${id}-stage`} className={label}>
              Status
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
        <div>
          <label htmlFor={`${id}-role`} className={label}>
            Role {optional}
          </label>
          <input
            id={`${id}-role`}
            value={role}
            maxLength={FIELD_LIMITS.role}
            placeholder="2028 Investment Banking Summer Analyst"
            onChange={(e) => setRole(e.target.value)}
            className={cn(field, border())}
          />
        </div>
        <div className="grid grid-cols-2 gap-3 max-[460px]:grid-cols-1">
          <div>
            <label htmlFor={`${id}-applied`} className={label}>
              Applied on {optional}
            </label>
            <input
              id={`${id}-applied`}
              type="date"
              value={applied}
              onChange={(e) => setApplied(e.target.value)}
              className={cn(field, border())}
            />
          </div>
          <div>
            <label htmlFor={`${id}-next`} className={label}>
              Next date {optional}
            </label>
            <input
              id={`${id}-next`}
              type="date"
              value={next}
              aria-describedby={`${id}-next-hint`}
              onChange={(e) => setNext(e.target.value)}
              className={cn(field, border())}
            />
            <p id={`${id}-next-hint`} className="mt-1.5 text-[12px] text-muted">
              A deadline, test or interview.
            </p>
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
        <div>
          <label htmlFor={`${id}-notes`} className={label}>
            Notes {optional}
          </label>
          <textarea
            id={`${id}-notes`}
            value={notes}
            rows={3}
            maxLength={FIELD_LIMITS.notes}
            placeholder="Who you spoke to, what the process looks like, what to prepare"
            onChange={(e) => setNotes(e.target.value)}
            className={cn('question-note', field, border())}
          />
        </div>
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
