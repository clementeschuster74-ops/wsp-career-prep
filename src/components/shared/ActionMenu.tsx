import { Ellipsis, type LucideIcon } from 'lucide-react'
import { useEffect, useEffectEvent, useId, useRef, useState, type RefObject } from 'react'
import { Tooltip } from '@/components/questions/MetaIcons'
import { exit } from '@/lib/motion'
import { cn } from '@/lib/utils'

// Closes a menu or popover on a press outside `root` or on Escape (`escape` says which, so Escape
// can hand focus back to its button while a click elsewhere leaves focus where it went).
export function useDismiss(
  open: boolean,
  root: RefObject<HTMLElement | null>,
  close: (escape: boolean) => void,
) {
  const onPointerDown = useEffectEvent((e: PointerEvent) => {
    if (!root.current?.contains(e.target as Node)) close(false)
  })
  const onKeyDown = useEffectEvent((e: KeyboardEvent) => {
    if (e.key === 'Escape') close(true)
  })
  useEffect(() => {
    if (!open) return
    document.addEventListener('pointerdown', onPointerDown)
    document.addEventListener('keydown', onKeyDown)
    return () => {
      document.removeEventListener('pointerdown', onPointerDown)
      document.removeEventListener('keydown', onKeyDown)
    }
  }, [open])
}

export type MenuAction = { icon: LucideIcon; label: string; onSelect: () => void }

// A "…" button with a menu of tertiary actions (the question card's, Progress's). A menu in the
// ARIA sense: arrows move, Escape closes back to the button, Tab leaves. Choosing an item leaves
// focus on the button, so a dialog it opens hands focus back there.
export function ActionMenu({
  label,
  actions,
  className,
}: {
  label: string
  actions: MenuAction[]
  className?: string
}) {
  const [open, setOpen] = useState(false)
  const rootRef = useRef<HTMLDivElement>(null)
  const buttonRef = useRef<HTMLButtonElement>(null)
  const menuRef = useRef<HTMLDivElement>(null)
  const menuId = useId()
  const close = (refocus: boolean) => {
    exit(menuRef.current, () => setOpen(false))
    if (refocus) buttonRef.current?.focus()
  }
  useDismiss(open, rootRef, close)
  useEffect(() => {
    if (open) menuRef.current?.querySelector<HTMLElement>('[role="menuitem"]')?.focus()
  }, [open])
  const items = () => [
    ...(menuRef.current?.querySelectorAll<HTMLElement>('[role="menuitem"]') ?? []),
  ]
  return (
    <div ref={rootRef} className="relative">
      <Tooltip label="More">
        <button
          ref={buttonRef}
          type="button"
          aria-label={label}
          aria-haspopup="menu"
          aria-expanded={open}
          aria-controls={open ? menuId : undefined}
          onClick={() => (open ? close(false) : setOpen(true))}
          onKeyDown={(e) => {
            if (e.key !== 'ArrowDown' && e.key !== 'ArrowUp') return
            e.preventDefault()
            setOpen(true)
          }}
          className={cn('flex size-11 items-center justify-center rounded-full', className)}
        >
          <Ellipsis aria-hidden="true" className="mark-icon size-7" strokeWidth={1.75} />
        </button>
      </Tooltip>
      {open && (
        <div
          ref={menuRef}
          id={menuId}
          role="menu"
          aria-label={label}
          onKeyDown={(e) => {
            const all = items()
            const at = all.indexOf(document.activeElement as HTMLElement)
            const to =
              e.key === 'ArrowDown'
                ? (at + 1) % all.length
                : e.key === 'ArrowUp'
                  ? (at - 1 + all.length) % all.length
                  : e.key === 'Home'
                    ? 0
                    : e.key === 'End'
                      ? all.length - 1
                      : null
            if (e.key === 'Tab') close(false)
            if (to === null) return
            e.preventDefault()
            all[to]?.focus()
          }}
          className="absolute top-full right-0 z-30 mt-1 w-max rounded-xl border border-card-border bg-surface p-1.5 shadow-lg"
        >
          {actions.map(({ icon: Icon, label, onSelect }) => (
            <button
              key={label}
              type="button"
              role="menuitem"
              tabIndex={-1}
              onClick={() => {
                buttonRef.current?.focus()
                setOpen(false)
                onSelect()
              }}
              className="flex min-h-11 w-full items-center gap-2.5 rounded-lg pr-4 pl-3 text-left text-[14px] text-ink hover:bg-row hover:text-ink-strong focus-visible:bg-row"
            >
              <Icon aria-hidden="true" className="size-4 text-icon-muted" strokeWidth={2} />
              {label}
            </button>
          ))}
        </div>
      )}
    </div>
  )
}
