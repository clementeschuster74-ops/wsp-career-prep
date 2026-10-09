import { Check, ChevronDown } from 'lucide-react'
import { useEffect, useId, useRef, useState, type KeyboardEvent } from 'react'
import { COACH_MODES, type CoachMode, type SessionType } from '@/lib/coachMode'
import { exit } from '@/lib/motion'
import { cn } from '@/lib/utils'

const TYPES: SessionType[] = ['study', 'mock']

// Sessions' type picker, in the composer where a chat app keeps its model picker: a pill that opens
// a radio menu of Study and Mock interview. Arrows, Home and End move; Enter or Space picks; Escape
// (back to the pill), Tab or a click elsewhere closes it, playing its exit; focus moves at once.
export function SessionPicker({
  value,
  onChange,
}: {
  value: SessionType
  onChange: (type: SessionType) => void
}) {
  const [open, setOpen] = useState(false)
  const pill = useRef<HTMLButtonElement>(null)
  const menu = useRef<HTMLDivElement>(null)
  const id = useId()
  const current = COACH_MODES[value]
  const items = () => [
    ...(menu.current?.querySelectorAll<HTMLElement>('[role="menuitemradio"]') ?? []),
  ]
  const close = (focusPill = true) => {
    exit(menu.current, () => setOpen(false))
    if (focusPill) pill.current?.focus()
  }

  useEffect(() => {
    if (!open) return
    // Opening focuses the current type.
    items()
      .find((item) => item.getAttribute('aria-checked') === 'true')
      ?.focus()
    const outside = (event: PointerEvent) => {
      const target = event.target as Node
      if (!menu.current?.contains(target) && !pill.current?.contains(target)) close(false)
    }
    document.addEventListener('pointerdown', outside)
    return () => document.removeEventListener('pointerdown', outside)
  }, [open])

  const onMenuKey = (event: KeyboardEvent) => {
    const list = items()
    const i = list.indexOf(document.activeElement as HTMLElement)
    const to: Record<string, number> = {
      ArrowDown: i + 1,
      ArrowUp: i - 1,
      Home: 0,
      End: list.length - 1,
    }
    if (event.key in to) {
      event.preventDefault()
      list[(to[event.key] + list.length) % list.length]?.focus()
    } else if (event.key === 'Escape') {
      event.preventDefault()
      event.stopPropagation()
      close()
    } else if (event.key === 'Tab') close(false)
  }

  return (
    <div className="coach-picker enter-fade">
      <button
        ref={pill}
        type="button"
        className="coach-picker-pill"
        aria-haspopup="menu"
        aria-expanded={open}
        aria-controls={open ? id : undefined}
        aria-label={`Session type: ${current.name}`}
        onClick={() => (open ? close(false) : setOpen(true))}
        onKeyDown={(event) => {
          if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
            event.preventDefault()
            setOpen(true)
          }
        }}
      >
        {/* The type crossfades as it changes; the pill says just "Mock" for Mock interview. */}
        <current.icon
          key={`${value} icon`}
          className="enter-fade size-4 shrink-0 text-brand"
          strokeWidth={2}
          aria-hidden="true"
        />
        <span key={value} className="coach-picker-name enter-fade">
          {value === 'mock' ? 'Mock' : current.name}
        </span>
        <ChevronDown
          className={cn('coach-picker-chevron size-4 shrink-0', open && 'rotate-180')}
          strokeWidth={1.75}
          aria-hidden="true"
        />
      </button>
      {open && (
        <div
          ref={menu}
          id={id}
          role="menu"
          aria-label="Session type"
          onKeyDown={onMenuKey}
          className="coach-picker-menu"
        >
          {TYPES.map((type) => {
            const m = COACH_MODES[type]
            return (
              <button
                key={type}
                type="button"
                role="menuitemradio"
                aria-checked={type === value}
                className="coach-picker-item"
                onClick={() => {
                  onChange(type)
                  close()
                }}
              >
                <span className="flex size-8 shrink-0 items-center justify-center rounded-lg bg-brand-soft">
                  <m.icon className="size-[17px] text-brand" strokeWidth={2} aria-hidden="true" />
                </span>
                <span className="min-w-0 flex-1">
                  <span className="block text-[14px] font-semibold">{m.name}</span>
                  <span className="mt-0.5 block text-[12.5px] leading-[1.4] text-card-body">
                    {m.desc}
                  </span>
                </span>
                <Check
                  className={cn('mt-2 size-4 shrink-0 text-brand', type !== value && 'invisible')}
                  strokeWidth={2.25}
                  aria-hidden="true"
                />
              </button>
            )
          })}
        </div>
      )}
    </div>
  )
}

// Inside a conversation the mode is set; the composer shows it where the picker would be.
export function ModeLabel({ mode }: { mode: CoachMode }) {
  const m = COACH_MODES[mode]
  return (
    <span className="coach-mode-label" title="The mode is set for this conversation">
      <m.icon className="size-4 shrink-0" strokeWidth={2} aria-hidden="true" />
      <span className="sr-only">Mode: </span>
      {mode === 'mock' ? 'Mock' : m.name}
    </span>
  )
}
