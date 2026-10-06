import { CircleQuestionMark } from 'lucide-react'
import { useEffect, useId, useRef, useState } from 'react'

// Placeholder copy. Edit the heading and steps here.
const HEADING = 'How coaching works'
const STEPS = [
  {
    title: 'Pick a session',
    body: 'Each card is a guided coaching session on one topic from the curriculum.',
  },
  {
    title: 'Pick up where you left off',
    body: "Sessions you've started stay in the sidebar under In Progress.",
  },
]

// Small help link that opens a popover. Closes on outside click, Esc, or clicking the link again.
export function HowCoachingWorks() {
  const [open, setOpen] = useState(false)
  const rootRef = useRef<HTMLDivElement>(null)
  const buttonRef = useRef<HTMLButtonElement>(null)
  const id = useId()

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
  }, [open])

  return (
    <div ref={rootRef} className="relative">
      <button
        ref={buttonRef}
        type="button"
        aria-expanded={open}
        aria-controls={`${id}-popover`}
        onClick={() => setOpen((o) => !o)}
        className="flex items-center gap-[6px] text-[12.5px] text-card-body transition-colors hover:text-ink-strong aria-expanded:text-ink-strong"
      >
        <CircleQuestionMark className="size-[15px]" strokeWidth={2} />
        How coaching works
      </button>

      {open && (
        <div
          id={`${id}-popover`}
          role="dialog"
          aria-labelledby={`${id}-heading`}
          className="absolute top-full right-0 z-20 mt-2 w-80 rounded-xl border border-card-border bg-surface p-4 shadow-lg"
        >
          <h2 id={`${id}-heading`} className="text-[14px] font-semibold text-ink-strong">
            {HEADING}
          </h2>
          <ol className="mt-3 space-y-3">
            {STEPS.map((step, i) => (
              <li key={step.title} className="flex gap-3">
                <span className="flex size-5 shrink-0 items-center justify-center rounded-full bg-tab text-[11px] font-semibold text-ink-strong">
                  {i + 1}
                </span>
                <span className="text-[12.5px] leading-normal">
                  <span className="font-medium text-ink-strong">{step.title}.</span>{' '}
                  <span className="text-card-body">{step.body}</span>
                </span>
              </li>
            ))}
          </ol>
        </div>
      )}
    </div>
  )
}
