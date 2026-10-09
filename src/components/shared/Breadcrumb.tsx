import { ChevronLeft } from 'lucide-react'
import type { ReactNode } from 'react'
import { COACH_MODES, goTo, type CoachMode } from '@/lib/coachMode'

// The one breadcrumb for AI Coach pages: a back chevron, AI Coach, the mode, then where you are
// (a study session, Ask's chat, a mock's setup, run or results), always on one line (the current
// page truncates). Back goes to the mode's page, or from a mode's page to the AI Coach start
// screen. On phones "AI Coach" is dropped (the back chevron goes there or nearer) and the mode
// shows as its icon. Anything else in the bar goes after.
export function Breadcrumb({
  mode,
  current,
  children,
}: {
  mode: CoachMode
  current?: string
  children?: ReactNode
}) {
  const m = COACH_MODES[mode]
  const up = current ? m.home : '/coach'
  const chip = (
    <>
      <m.icon className="size-3.5 shrink-0" strokeWidth={2} aria-hidden="true" />
      <span className={current ? 'max-[430px]:sr-only' : undefined}>{m.name}</span>
    </>
  )
  return (
    <nav
      aria-label="Breadcrumb"
      className="wsp-breadcrumb flex min-h-[52px] shrink-0 items-center gap-2 py-1"
    >
      <button
        type="button"
        onClick={() => goTo(up)}
        aria-label={up === '/coach' ? 'Back to AI Coach' : `Back to ${m.name}`}
        className="-ml-2.5 flex size-11 shrink-0 items-center justify-center rounded-lg text-muted hover:bg-row hover:text-ink-strong"
      >
        <ChevronLeft className="size-[18px]" strokeWidth={1.75} aria-hidden="true" />
      </button>
      <ol className="flex min-w-0 flex-1 items-center gap-2 text-[13.5px] leading-5">
        <li className="shrink-0 max-[700px]:hidden">
          <button
            type="button"
            onClick={() => goTo('/coach')}
            className="text-muted hover:text-ink-strong hover:underline"
          >
            AI Coach
          </button>
        </li>
        <li aria-hidden="true" className="text-icon-faint max-[700px]:hidden">
          /
        </li>
        <li className="shrink-0" aria-current={current ? undefined : 'page'}>
          {current && m.home !== '/coach' ? (
            <button type="button" onClick={() => goTo(m.home)} className="wsp-crumb-mode">
              {chip}
            </button>
          ) : (
            <span className="wsp-crumb-mode">{chip}</span>
          )}
        </li>
        {current && (
          <li
            className="min-w-0 truncate font-medium text-ink-strong"
            aria-current="page"
            title={current}
          >
            {current}
          </li>
        )}
      </ol>
      {children}
    </nav>
  )
}
