import { ChevronLeft } from 'lucide-react'
import type { ReactNode } from 'react'
import { COACH_MODES, goTo, openStart, type CoachMode } from '@/lib/coachMode'

// The one breadcrumb for AI Coach pages: a back chevron, then AI Coach / Chat, or AI Coach /
// Study / Mock (on mock interviews only) / where you are (a study session, a mock's setup, run or
// results, a library), always on one line (the current page truncates). Back opens the start
// screen on the same place and type. On phones "AI Coach" drops out (the chevron goes there) and
// the type shows as its icon. Anything else in the bar goes after.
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
  const m = COACH_MODES[mode]
  const place = mode === 'ask' ? 'Chat' : 'Study'
  const back = () => openStart(mode)
  return (
    <nav
      aria-label="Breadcrumb"
      className="wsp-breadcrumb flex min-h-[52px] shrink-0 items-center gap-2 py-1"
    >
      <button
        type="button"
        onClick={back}
        aria-label={`Back to ${place}`}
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
        {mode === 'mock' && (
          <li aria-hidden="true" className="text-icon-faint">
            /
          </li>
        )}
        {mode === 'mock' && (
          <li className="wsp-crumb-mode shrink-0">
            <m.icon className="size-3.5 shrink-0" strokeWidth={2} aria-hidden="true" />
            <span className="max-[430px]:sr-only">{m.name.split(' ')[0]}</span>
          </li>
        )}
        {/* In a mock the mode chip stands between them */}
        {current && mode !== 'mock' && (
          <li aria-hidden="true" className="text-icon-faint">
            /
          </li>
        )}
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
