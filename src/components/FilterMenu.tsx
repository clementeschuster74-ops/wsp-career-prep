import { Check, SlidersHorizontal } from 'lucide-react'
import { useEffect, useId, useRef, useState, type RefObject } from 'react'
import { cn } from '@/lib/utils'

export type FilterOption<T extends string> = { value: T; label: string; short?: string }

// Closes a menu on a click outside it or on Escape (which returns focus to its button).
function useDismiss(
  open: boolean,
  setOpen: (open: boolean) => void,
  rootRef: RefObject<HTMLDivElement | null>,
  buttonRef: RefObject<HTMLButtonElement | null>,
) {
  useEffect(() => {
    if (!open) return
    const onPointerDown = (e: PointerEvent) => {
      if (!rootRef.current?.contains(e.target as Node)) setOpen(false)
    }
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        setOpen(false)
        buttonRef.current?.focus()
      }
    }
    document.addEventListener('pointerdown', onPointerDown)
    document.addEventListener('keydown', onKeyDown)
    return () => {
      document.removeEventListener('pointerdown', onPointerDown)
      document.removeEventListener('keydown', onKeyDown)
    }
  }, [open, setOpen, rootRef, buttonRef])
}

// Small dropdown. The button shows the current choice (its `short` label if it has one) and turns
// darker when set to anything other than the first ("All") option, or always with `emphasize`.
export function FilterMenu<T extends string>({
  label,
  options,
  value,
  onChange,
  emphasize = false,
}: {
  label: string
  options: FilterOption<T>[]
  value: T
  onChange: (value: T) => void
  emphasize?: boolean
}) {
  const [open, setOpen] = useState(false)
  const rootRef = useRef<HTMLDivElement>(null)
  const buttonRef = useRef<HTMLButtonElement>(null)
  const id = useId()
  const current = options.find((o) => o.value === value) ?? options[0]
  const active = emphasize || value !== options[0].value

  useDismiss(open, setOpen, rootRef, buttonRef)

  return (
    <div ref={rootRef} className="relative">
      <button
        ref={buttonRef}
        type="button"
        aria-label={`${label}: ${current.label}`}
        aria-haspopup="menu"
        aria-expanded={open}
        aria-controls={`${id}-list`}
        onClick={() => setOpen((o) => !o)}
        className={cn(
          'flex h-6 items-center gap-1 rounded-md px-2 text-[12px] transition-colors hover:bg-row',
          active ? 'font-medium text-ink-strong' : 'text-muted',
        )}
      >
        {current.short ?? current.label}
        <SlidersHorizontal className="size-3.5" strokeWidth={2} />
      </button>

      {open && (
        <ul
          id={`${id}-list`}
          role="menu"
          aria-label={label}
          className="absolute top-full left-0 z-20 mt-1 min-w-44 rounded-lg border border-card-border bg-surface py-1 shadow-lg"
        >
          {options.map((o) => (
            <li key={o.value} role="none">
              <button
                type="button"
                role="menuitemradio"
                aria-checked={o.value === value}
                onClick={() => {
                  onChange(o.value)
                  setOpen(false)
                  buttonRef.current?.focus()
                }}
                className="flex h-8 w-full items-center justify-between gap-3 px-3 text-left text-[12.5px] whitespace-nowrap text-ink hover:bg-row"
              >
                {o.label}
                {o.value === value && (
                  <Check className="size-3.5 text-ink-strong" strokeWidth={2} />
                )}
              </button>
            </li>
          ))}
        </ul>
      )}
    </div>
  )
}
