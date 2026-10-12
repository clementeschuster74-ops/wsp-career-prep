import { FlaskConical } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'
import { resetProgress, useProgress } from '@/data/progress'
import { useRole } from '@/lib/role'
import { cn } from '@/lib/utils'

// For people reviewing the prototype: fill this browser with a made-up student's progress (see
// data/demo) so every screen has something to show, or clear it. Hidden when the build sets
// VITE_HIDE_DEMO=true.
export const showDemo = import.meta.env.VITE_HIDE_DEMO !== 'true'

export function DemoMenu() {
  const role = useRole()
  const progress = useProgress()
  const [open, setOpen] = useState(false)
  const rootRef = useRef<HTMLDivElement>(null)
  useEffect(() => {
    if (!open) return
    const onPointerDown = (e: PointerEvent) => {
      if (!rootRef.current?.contains(e.target as Node)) setOpen(false)
    }
    const onKeyDown = (e: KeyboardEvent) => e.key === 'Escape' && setOpen(false)
    document.addEventListener('pointerdown', onPointerDown)
    document.addEventListener('keydown', onKeyDown)
    return () => {
      document.removeEventListener('pointerdown', onPointerDown)
      document.removeEventListener('keydown', onKeyDown)
    }
  }, [open])
  // Anything saved at all: drills, stars, study progress, conversations or mock interviews.
  const hasProgress = (
    ['drills', 'starred', 'focus', 'sessions', 'conversations', 'mocks'] as const
  ).some((k) => Object.keys(progress[k]).length > 0)
  // Both replace what's here, so ask first when there's something to lose.
  const confirmed = (what: string) =>
    !hasProgress || window.confirm(`${what} This replaces the progress saved in this browser.`)

  const item =
    'block w-full rounded-md px-2.5 py-1.5 text-left text-[12.5px] text-ink hover:bg-row hover:text-ink-strong'
  return (
    <div ref={rootRef} className="relative shrink-0">
      <button
        type="button"
        aria-label="Demo progress"
        title="Demo progress"
        aria-expanded={open}
        onClick={() => setOpen((o) => !o)}
        className={cn(
          'flex size-11 items-center justify-center text-ink opacity-50 hover:opacity-100',
          open && 'opacity-100',
        )}
      >
        <FlaskConical className="size-[22px]" strokeWidth={1.75} />
      </button>
      {open && (
        <div
          role="menu"
          aria-label="Demo progress"
          className="sidebar-demo-menu absolute bottom-full left-1/2 z-40 mb-2 w-[230px] -translate-x-1/2 rounded-xl border border-card-border bg-surface p-1.5 shadow-lg"
        >
          <p className="px-2.5 pt-1 pb-1.5 text-[11.5px] leading-snug text-muted">
            For reviewers: see the app partway through preparing for {role}.
          </p>
          <button
            type="button"
            role="menuitem"
            className={item}
            onClick={async () => {
              if (!confirmed('Load demo progress?')) return
              const { loadDemoProgress } = await import('@/data/demo')
              loadDemoProgress(role)
              setOpen(false)
            }}
          >
            Load demo progress
          </button>
          <button
            type="button"
            role="menuitem"
            disabled={!hasProgress}
            className={cn(item, 'disabled:text-icon-faint disabled:hover:bg-transparent')}
            onClick={() => {
              if (!confirmed('Reset to a fresh start?')) return
              resetProgress()
              setOpen(false)
            }}
          >
            Reset to a fresh start
          </button>
        </div>
      )}
    </div>
  )
}
