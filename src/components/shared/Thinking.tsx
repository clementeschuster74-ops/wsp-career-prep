import type { ReactNode } from 'react'

// The calm "working on it" mark in every AI conversation: three dots that fade in turn (still
// under reduced motion; the dots' CSS is src/shared.css, which the Coach's streaming mark uses
// too). `children` is visible text; otherwise `label` is read to screen readers.
export function Thinking({ label, children }: { label: string; children?: ReactNode }) {
  return (
    <p
      role="status"
      className="enter-fade flex items-center gap-2 py-2 text-[13.5px] text-muted"
      aria-label={label}
    >
      {children ?? <span className="sr-only">{label}</span>}
      <span className="flex gap-1" aria-hidden="true">
        {[0, 1, 2].map((i) => (
          <span key={i} className="wsp-typing-dot size-1.5 rounded-full bg-icon-muted" />
        ))}
      </span>
    </p>
  )
}
