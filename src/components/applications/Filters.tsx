import { Check, ChevronDown } from 'lucide-react'
import { useEffect, useId, useRef, useState } from 'react'
import { useDismiss } from '@/lib/dismiss'
import { cn } from '@/lib/utils'

// The tracker's filter bar: a bold name above a plain control, like a spreadsheet's toolbar. A
// filter that narrows the table is outlined in Prep Cyan.
export const filterLabel =
  'flex flex-col items-center gap-1 text-[14px] font-semibold text-ink-strong'
export const filterControl =
  'min-h-8 w-[200px] rounded-lg border border-control-border bg-surface text-[14px] font-normal text-ink-strong'
const on = 'border-brand bg-brand-soft text-brand'

type Option<T> = { id: T; label: string }

// One choice, or "No filter".
export function Filter<T extends string>({
  label,
  value,
  options,
  onChange,
}: {
  label: string
  value: T | ''
  options: readonly Option<T>[]
  onChange: (value: T | '') => void
}) {
  return (
    <label className={filterLabel}>
      {label}
      <select
        value={value}
        onChange={(e) => onChange(e.target.value as T | '')}
        className={cn(
          filterControl,
          'cursor-pointer appearance-none py-1 pr-8 pl-2.5',
          value ? on : 'text-muted',
        )}
      >
        <option value="">No filter</option>
        {options.map((o) => (
          <option key={o.id} value={o.id}>
            {o.label}
          </option>
        ))}
      </select>
    </label>
  )
}

// Any number of choices: a button that opens a list of checkboxes right under it. It stays open
// while choices are ticked; Escape or a press outside closes it. A menu in the ARIA sense, like
// the status menu: arrows move, Space or Enter ticks.
export function MultiFilter<T extends string>({
  label,
  value,
  options,
  empty = 'Nothing to choose yet',
  onChange,
}: {
  label: string
  value: readonly T[]
  options: readonly Option<T>[]
  empty?: string
  onChange: (value: T[]) => void
}) {
  const [open, setOpen] = useState(false)
  const root = useRef<HTMLDivElement>(null)
  const button = useRef<HTMLButtonElement>(null)
  const menu = useRef<HTMLDivElement>(null)
  const id = useId()
  const close = (refocus: boolean) => {
    setOpen(false)
    if (refocus) button.current?.focus()
  }
  useDismiss(open, root, close)
  useEffect(() => {
    if (open) menu.current?.querySelector<HTMLElement>('[role="menuitemcheckbox"]')?.focus()
  }, [open])
  const chosen = options.filter((o) => value.includes(o.id))
  const summary =
    chosen.length === 0
      ? 'No filters applied'
      : chosen.length === 1
        ? chosen[0].label
        : `${chosen.length} selected`

  return (
    <div ref={root} className={cn(filterLabel, 'relative')}>
      <span id={`${id}-label`}>{label}</span>
      <button
        ref={button}
        type="button"
        aria-labelledby={`${id}-label ${id}-value`}
        aria-haspopup="menu"
        aria-expanded={open}
        aria-controls={open ? id : undefined}
        onClick={() => (open ? close(false) : setOpen(true))}
        onKeyDown={(e) => {
          if (e.key !== 'ArrowDown' && e.key !== 'ArrowUp') return
          e.preventDefault()
          setOpen(true)
        }}
        className={cn(
          filterControl,
          'flex items-center justify-between gap-2 px-2.5 text-left',
          chosen.length ? on : 'text-muted',
        )}
      >
        <span id={`${id}-value`} className="whitespace-nowrap">
          {summary}
        </span>
        <ChevronDown aria-hidden="true" className="size-4 shrink-0" strokeWidth={2} />
      </button>
      {open && (
        <div
          ref={menu}
          id={id}
          role="menu"
          aria-label={label}
          onKeyDown={(e) => {
            const all = [...(menu.current?.querySelectorAll<HTMLElement>('[role]') ?? [])]
            const at = all.indexOf(document.activeElement as HTMLElement)
            const to = {
              ArrowDown: (at + 1) % all.length,
              ArrowUp: (at - 1 + all.length) % all.length,
              Home: 0,
              End: all.length - 1,
            }[e.key]
            if (e.key === 'Tab') close(false)
            if (to === undefined) return
            e.preventDefault()
            all[to]?.focus()
          }}
          className="absolute top-full left-1/2 z-40 mt-1 max-h-72 w-[220px] -translate-x-1/2 overflow-y-auto overscroll-contain rounded-xl border border-control-border bg-surface text-[14px] font-normal shadow-lg"
        >
          {options.length ? (
            options.map((o) => {
              const ticked = value.includes(o.id)
              return (
                <button
                  key={o.id}
                  type="button"
                  role="menuitemcheckbox"
                  aria-checked={ticked}
                  tabIndex={-1}
                  onClick={() =>
                    onChange(ticked ? value.filter((v) => v !== o.id) : [...value, o.id])
                  }
                  className="flex min-h-8 w-full items-center gap-2.5 border-t border-card-border px-3 text-left text-ink-strong first:border-t-0 hover:bg-row focus-visible:bg-row focus-visible:outline-offset-[-3px]!"
                >
                  <span
                    aria-hidden="true"
                    className={cn(
                      'flex size-4 shrink-0 items-center justify-center rounded-[4px] border',
                      ticked ? 'border-brand bg-brand text-page' : 'border-control-border',
                    )}
                  >
                    {ticked && <Check className="size-3" strokeWidth={3} />}
                  </span>
                  {o.label}
                </button>
              )
            })
          ) : (
            <p className="px-3 py-2 text-muted">{empty}</p>
          )}
        </div>
      )}
    </div>
  )
}
