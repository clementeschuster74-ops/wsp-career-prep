import { Check, ChevronDown } from 'lucide-react'
import { useEffect, useId, useLayoutEffect, useRef, useState } from 'react'
import { STAGES, type Stage } from '@/data/applications'
import { useDismiss } from '@/lib/dismiss'
import { cn } from '@/lib/utils'

// Each status's color, upright except Not Applied (red italic, like Trackr): Prep Cyan while the
// process runs, plain once merely interested, green for an offer, Weak red when rejected, muted when
// not interested.
const inPlay = 'text-brand'
const TONE: Record<Stage, string> = {
  interested: 'text-ink-strong',
  applied: inPlay,
  'online-test': inPlay,
  'case-study': inPlay,
  hirevue: inPlay,
  phone: inPlay,
  video: inPlay,
  interview: inPlay,
  superday: inPlay,
  offer: 'font-bold text-progress',
  rejected: 'text-weak',
  'not-interested': 'text-muted',
  'not-applied': 'text-weak italic',
}
const labelOf = (stage: Stage) => STAGES.find((s) => s.id === stage)!.label

// A row's status: the whole cell is the button, and its list opens right under it, as wide as the
// column (above it when there's more room there). The list floats over the page (fixed), so the
// table's frame never cuts it off, and like a native dropdown it closes when the page or the table
// scrolls. A menu in the ARIA sense, like ActionMenu: arrows move, Escape closes back to the
// button, Tab leaves; it opens on the current status.
export function StatusMenu({
  value,
  label,
  onChange,
}: {
  value: Stage
  label: string
  onChange: (stage: Stage) => void
}) {
  const [open, setOpen] = useState(false)
  const root = useRef<HTMLDivElement>(null)
  const button = useRef<HTMLButtonElement>(null)
  const menu = useRef<HTMLDivElement>(null)
  const id = useId()
  const close = (refocus: boolean) => {
    setOpen(false)
    if (refocus) button.current?.focus({ preventScroll: true })
  }
  useDismiss(open, root, close)
  // Placed before it paints: under the cell, or above it when the window has more room there.
  useLayoutEffect(() => {
    const list = menu.current
    const cell = button.current?.getBoundingClientRect()
    if (!open || !list || !cell) return
    const below = innerHeight - cell.bottom
    const up = below < list.offsetHeight && cell.top > below
    Object.assign(list.style, {
      left: `${cell.left}px`,
      width: `${cell.width}px`,
      top: up ? '' : `${cell.bottom}px`,
      bottom: up ? `${innerHeight - cell.top}px` : '',
      maxHeight: `${Math.max(up ? cell.top : below, 160) - 8}px`,
    })
    list.querySelector<HTMLElement>('[aria-checked="true"]')?.focus({ preventScroll: true })
  }, [open])
  useEffect(() => {
    if (!open) return
    // Closing keeps focus on the status when it was in the list.
    const shut = () => close(!!menu.current?.contains(document.activeElement))
    const away = (e: Event) =>
      !(e.target instanceof Node && menu.current?.contains(e.target)) && shut()
    window.addEventListener('scroll', away, true)
    window.addEventListener('resize', shut)
    return () => {
      window.removeEventListener('scroll', away, true)
      window.removeEventListener('resize', shut)
    }
  }, [open])
  const pick = (stage: Stage) => {
    close(true)
    if (stage !== value) onChange(stage)
  }

  return (
    <div ref={root} className="relative">
      <button
        ref={button}
        type="button"
        aria-label={`${label}: ${labelOf(value)}`}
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
          'relative flex min-h-7 w-full items-center justify-center pr-7 pl-3 text-[14px] whitespace-nowrap focus-visible:outline-offset-[-3px]! pointer-coarse:min-h-11',
          TONE[value],
          open && 'outline-2 outline-offset-[-2px] outline-brand',
        )}
      >
        {labelOf(value)}
        <ChevronDown
          aria-hidden="true"
          className={cn(
            'absolute right-2.5 size-4 text-ink-strong transition-transform motion-reduce:transition-none',
            open && 'rotate-180',
          )}
          strokeWidth={2.25}
        />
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
          className="fixed z-50 overflow-y-auto overscroll-contain rounded-md border border-control-border bg-surface shadow-lg"
        >
          {STAGES.map((s) => {
            const on = s.id === value
            return (
              <button
                key={s.id}
                type="button"
                role="menuitemradio"
                aria-checked={on}
                tabIndex={-1}
                onClick={() => pick(s.id)}
                className={cn(
                  'flex min-h-8 w-full items-center justify-between gap-2 border-t border-card-border px-3 text-left text-[14px] whitespace-nowrap text-ink-strong first:border-t-0 hover:bg-row focus-visible:bg-row focus-visible:outline-offset-[-3px]! pointer-coarse:min-h-11',
                  on && 'bg-row font-semibold',
                )}
              >
                {s.label}
                {on && (
                  <Check
                    aria-hidden="true"
                    className="size-4 shrink-0 text-brand"
                    strokeWidth={2.5}
                  />
                )}
              </button>
            )
          })}
        </div>
      )}
    </div>
  )
}
