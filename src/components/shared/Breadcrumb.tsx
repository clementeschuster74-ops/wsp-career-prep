import { ChevronLeft } from 'lucide-react'
import type { ReactNode } from 'react'

// The one breadcrumb for AI Coach pages (a study session, a mock interview's setup, run and
// results): a back chevron, the parent, then where you are. Anything else in the bar goes after.
export function Breadcrumb({
  parent,
  current,
  backLabel,
  onBack,
  children,
}: {
  parent: string
  current: ReactNode
  backLabel: string
  onBack: () => void
  children?: ReactNode
}) {
  return (
    <nav
      aria-label="Breadcrumb"
      className="wsp-breadcrumb flex min-h-[52px] shrink-0 items-center gap-2 py-1"
    >
      <button
        type="button"
        onClick={onBack}
        aria-label={backLabel}
        className="-ml-2.5 flex size-10 shrink-0 items-center justify-center rounded-lg text-muted hover:bg-row hover:text-ink-strong"
      >
        <ChevronLeft className="size-[18px]" strokeWidth={1.75} aria-hidden="true" />
      </button>
      <ol className="flex min-w-0 flex-1 flex-wrap items-center gap-x-2 gap-y-1 text-[13.5px] leading-5">
        <li className="max-w-full min-w-0">
          {/* Repeats the 44px back chevron, so on phones it can stay text height. */}
          <button
            type="button"
            onClick={onBack}
            className="min-h-0! max-w-full min-w-0! text-left [overflow-wrap:anywhere] text-muted hover:text-ink-strong hover:underline"
          >
            {parent}
          </button>
        </li>
        <li aria-hidden="true" className="text-icon-faint">
          /
        </li>
        <li
          className="min-w-0 font-medium [overflow-wrap:anywhere] text-ink-strong"
          aria-current="page"
        >
          {current}
        </li>
      </ol>
      {children}
    </nav>
  )
}
