import { ChevronLeft } from 'lucide-react'
import type { ReactNode } from 'react'
import { goTo, openStart, type CoachMode } from '@/lib/coachMode'
import { historyState } from '@/lib/router'

// The one breadcrumb for AI Coach pages: a back chevron, then AI Coach / Chat, or AI Coach /
// Study / where you are (a study session, a mock's setup, run or results), which wraps rather
// than cuts. A page whose heading says where it is
// (a library) leaves that out. Back opens the start screen on the same place and type, or returns
// to Home when the page was opened from there. On phones
// "AI Coach" drops out (the chevron goes there). Anything else in the bar goes after.
export function Breadcrumb({
  mode,
  current,
  children,
}: {
  mode: CoachMode
  // Left out on Ask's chat, where Chat is the page.
  current?: string
  children?: ReactNode
}) {
  const place = mode === 'ask' ? 'Chat' : 'Study'
  // Opened from Home, the chevron goes back there; else to the start screen
  const fromHome = historyState()?.fromHome === true
  const back = () => openStart(mode)
  return (
    <nav
      aria-label="Breadcrumb"
      className="wsp-breadcrumb flex min-h-[52px] shrink-0 items-center gap-2 py-1"
    >
      <button
        type="button"
        onClick={fromHome ? () => window.history.back() : back}
        aria-label={`Back to ${fromHome ? 'Home' : place}`}
        className="flex size-10 shrink-0 items-center justify-center rounded-lg border border-control-border text-ink-strong hover:bg-row max-[900px]:size-11 pointer-coarse:size-11"
      >
        <ChevronLeft className="size-5" strokeWidth={2} aria-hidden="true" />
      </button>
      <ol className="flex min-w-0 flex-1 items-center gap-2 text-[13.5px] leading-5">
        <li className="shrink-0 max-[700px]:hidden">
          <button
            type="button"
            onClick={() => goTo('/coach')}
            className="touch-target text-muted hover:text-ink-strong hover:underline"
          >
            AI Coach
          </button>
        </li>
        <li aria-hidden="true" className="text-icon-faint max-[700px]:hidden">
          /
        </li>
        {current ? (
          <li className="shrink-0">
            <button
              type="button"
              onClick={back}
              className="touch-target text-muted hover:text-ink-strong hover:underline"
            >
              {place}
            </button>
          </li>
        ) : (
          <li className="font-medium text-ink-strong" aria-current="page">
            {place}
          </li>
        )}
        {current && (
          <li aria-hidden="true" className="text-icon-faint">
            /
          </li>
        )}
        {current && (
          <li className="min-w-0 font-medium break-words text-ink-strong" aria-current="page">
            {current}
          </li>
        )}
      </ol>
      {children}
    </nav>
  )
}
