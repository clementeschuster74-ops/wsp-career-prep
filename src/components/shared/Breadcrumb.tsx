import { ChevronLeft } from 'lucide-react'
import type { ReactNode } from 'react'

// The one breadcrumb for AI Coach pages (a study session, a mock interview's setup, run and
// results): a back chevron, the parent, then where you are, always on one line (the current page
// truncates). On phones the parent is dropped: the back chevron already goes there. Anything else
// in the bar goes after.
export function Breadcrumb({
  parent,
  current,
  backLabel,
  onBack,
  children,
}: {
  parent: string
  current: string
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
      <ol className="flex min-w-0 flex-1 items-center gap-2 text-[13.5px] leading-5">
        <li className="shrink-0 max-[700px]:hidden">
          <button
            type="button"
            onClick={onBack}
            className="text-muted hover:text-ink-strong hover:underline"
          >
            {parent}
          </button>
        </li>
        <li aria-hidden="true" className="text-icon-faint max-[700px]:hidden">
          /
        </li>
        <li
          className="min-w-0 truncate font-medium text-ink-strong"
          aria-current="page"
          title={current}
        >
          {current}
        </li>
      </ol>
      {children}
    </nav>
  )
}
