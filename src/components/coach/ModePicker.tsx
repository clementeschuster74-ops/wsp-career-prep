import { Check, ChevronDown } from 'lucide-react'
import { useEffect, useId, useRef, useState, type KeyboardEvent } from 'react'
import { COACH_MODES, type CoachMode, type SessionType } from '@/lib/coachMode'
import { exit } from '@/lib/motion'
import { cn } from '@/lib/utils'

const TYPES: SessionType[] = ['study', 'mock']
// The menu also offers Chat, the way back to the Chat tab without scrolling up to it.
const MODES: CoachMode[] = ['ask', ...TYPES]

// Sessions' type picker, in the composer where a chat app keeps its model picker: a pill that opens
// a compact radio menu of Chat, Study and Mock interview (the heading above explains the one picked).
// Arrows, Home and End move; Enter or Space picks; Escape (back to the pill), Tab or a click
// elsewhere closes it, playing its exit; focus moves at once.
export function SessionPicker({
  value,
  onChange,
}: {
  value: SessionType
  onChange: (mode: CoachMode) => void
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
        {/* Both names share one cell, so the pill keeps the longer one's width and the controls
            after it never shift when the type changes. */}
        <span className="coach-picker-name">
          {TYPES.map((type) => (
            <span
              key={`${type} ${type === value}`}
              className={type === value ? 'enter-fade' : 'invisible'}
            >
              {type === 'mock' ? 'Mock' : COACH_MODES[type].name}
            </span>
          ))}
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
          aria-label="Mode"
          onKeyDown={onMenuKey}
          className="coach-picker-menu"
        >
          {MODES.map((mode) => {
            const m = COACH_MODES[mode]
            return (
              <button
                key={mode}
                type="button"
                role="menuitemradio"
                aria-checked={mode === value}
                className="coach-picker-item"
                onClick={() => {
                  onChange(mode)
                  // Chat has no picker, so focus is left where onChange put it.
                  close(mode !== 'ask')
                }}
              >
                <m.icon
                  className="size-4 shrink-0 text-icon-muted"
                  strokeWidth={2}
                  aria-hidden="true"
                />
                <span className="flex-1">{m.name}</span>
                <Check
                  className={cn('ml-3.5 size-4 shrink-0 text-brand', mode !== value && 'invisible')}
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
