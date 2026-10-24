import { useId, useState, type InputHTMLAttributes } from 'react'
import { ALL_FIRMS, firmKey } from '@/data/firms'
import { cn } from '@/lib/utils'

// The firm's name, with the listed banks suggested as it's typed: a short list right under the
// field (like the status menu), scrolling inside itself. A combobox in the ARIA sense: arrows move
// through the suggestions, Enter takes one, Escape closes the list without closing the dialog.
export function FirmField({
  value,
  onChange,
  className,
  ...input
}: {
  value: string
  onChange: (value: string) => void
} & Omit<InputHTMLAttributes<HTMLInputElement>, 'value' | 'onChange' | 'list'>) {
  const [open, setOpen] = useState(false)
  const [active, setActive] = useState(-1)
  const listId = useId()
  const typed = firmKey(value)
  const matches = ALL_FIRMS.filter((f) => firmKey(f).includes(typed))
  // Nothing to suggest once the name is exactly one of them.
  const shown =
    open && matches.length > 0 && !(matches.length === 1 && firmKey(matches[0]) === typed)
  const pick = (firm: string) => {
    onChange(firm)
    setOpen(false)
    setActive(-1)
  }

  return (
    <div className="relative">
      <input
        {...input}
        value={value}
        role="combobox"
        aria-autocomplete="list"
        aria-expanded={shown}
        aria-controls={shown ? listId : undefined}
        aria-activedescendant={shown && active >= 0 ? `${listId}-${active}` : undefined}
        autoComplete="off"
        onChange={(e) => {
          onChange(e.target.value)
          setOpen(true)
          setActive(-1)
        }}
        onFocus={() => setOpen(true)}
        onBlur={() => setOpen(false)}
        onKeyDown={(e) => {
          if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
            e.preventDefault()
            setOpen(true)
            const step = e.key === 'ArrowDown' ? 1 : -1
            setActive((i) => (i + step + matches.length) % matches.length)
          } else if (e.key === 'Enter' && shown && active >= 0) {
            e.preventDefault()
            pick(matches[active])
          } else if (e.key === 'Escape' && shown) {
            e.preventDefault()
            setOpen(false)
          }
        }}
        className={className}
      />
      {shown && (
        <ul
          id={listId}
          role="listbox"
          aria-label="Listed firms"
          className="absolute top-full left-0 z-30 max-h-60 w-full overflow-y-auto overscroll-contain rounded-b-md border border-control-border bg-surface shadow-lg"
        >
          {matches.map((firm, i) => (
            <li
              key={firm}
              id={`${listId}-${i}`}
              role="option"
              aria-selected={i === active}
              // Pressed before the field loses focus, so the list is still there to take the click.
              onMouseDown={(e) => {
                e.preventDefault()
                pick(firm)
              }}
              ref={(el) => {
                if (i === active) el?.scrollIntoView?.({ block: 'nearest' })
              }}
              className={cn(
                'flex min-h-9 cursor-pointer items-center border-t border-card-border px-3 text-[14px] text-ink-strong first:border-t-0 hover:bg-row',
                i === active && 'bg-row font-semibold',
              )}
            >
              {firm}
            </li>
          ))}
        </ul>
      )}
    </div>
  )
}
