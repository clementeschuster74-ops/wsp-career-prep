import { useCallback, useEffect, useRef, useState } from 'react'
import { BookOpen, Calculator, RefreshCw } from 'lucide-react'
import { navigate } from '@/lib/router'
import { goToPage } from '@/lib/lastPlace'
import { workspaceOrigin } from '@/lib/workspace'
import { CoachMark } from '@/components/shared/CoachMark'
import { useRole } from '@/lib/role'

export type CoachView = 'coach' | 'books' | 'paper-lbo'
const TITLES = { coach: 'Coach', books: 'Books', 'paper-lbo': 'Paper LBO' }

// Unmounting on navigation releases the original Coach's microphone and streams.
export function CoachWorkspace({ view }: { view: CoachView }) {
  const origin = workspaceOrigin(window.location)
  const frame = useRef<HTMLIFrameElement>(null)
  const [status, setStatus] = useState<'loading' | 'ready' | 'unavailable'>(() =>
    origin ? 'loading' : 'unavailable',
  )
  const [attempt, setAttempt] = useState(0)
  const title = TITLES[view]
  const ModuleIcon = view === 'books' ? BookOpen : Calculator
  const role = useRole()
  const synchronize = useCallback(() => {
    if (!origin) return
    frame.current?.contentWindow?.postMessage({ type: 'wsp-coach-navigate', view, role }, origin)
    frame.current?.contentWindow?.postMessage(
      {
        type: 'wsp-theme',
        theme: document.documentElement.classList.contains('dark') ? 'dark' : 'light',
      },
      origin,
    )
  }, [view, role, origin])
  useEffect(() => {
    if (!origin) return
    const timer = window.setTimeout(
      () => setStatus((s) => (s === 'ready' ? s : 'unavailable')),
      15000,
    )
    const ready = (event: MessageEvent) => {
      if (
        event.origin !== origin ||
        event.source !== frame.current?.contentWindow ||
        !['wsp-coach-ready', 'wsp-paper-lbo-back', 'wsp-coach-start-mock'].includes(
          event.data?.type,
        )
      )
        return
      if (event.data.type === 'wsp-coach-start-mock') {
        if (view === 'coach') navigate('/mock-interviews/new')
        return
      }
      if (event.data.type === 'wsp-paper-lbo-back') {
        if (view === 'paper-lbo') goToPage('question-bank', 'paper-lbo')
        return
      }
      window.clearTimeout(timer)
      setStatus('ready')
      synchronize()
    }
    window.addEventListener('message', ready)
    const observer = new MutationObserver(synchronize)
    observer.observe(document.documentElement, { attributes: true, attributeFilter: ['class'] })
    return () => {
      window.clearTimeout(timer)
      window.removeEventListener('message', ready)
      observer.disconnect()
    }
  }, [attempt, origin, synchronize, view])

  return (
    <section aria-label={title} className="module-workspace">
      {status !== 'ready' && (
        <div
          className="absolute inset-0 z-10 flex flex-col items-center justify-center gap-4 bg-page px-10 text-center"
          role="status"
        >
          {view === 'coach' ? (
            <CoachMark className="size-12" />
          ) : (
            <ModuleIcon aria-hidden="true" className="size-12 text-icon-muted" strokeWidth={1.5} />
          )}
          <h1 className="text-2xl font-semibold">
            {status === 'loading' ? `Opening ${title}…` : `${title} is not connected`}
          </h1>
          {status === 'unavailable' && (
            <>
              <p className="max-w-md text-sm leading-6 text-muted">
                {origin ? (
                  <>
                    Open “Start WSP Workspace.command” in the interview folder, then reconnect. Your
                    saved work stays on this computer.
                  </>
                ) : (
                  <>
                    This HTML was opened directly as a file, so its protected module cannot load.
                    Double-click “Start WSP Workspace.command” in this folder and use the workspace
                    tab it opens. Your saved work stays on this computer.
                  </>
                )}
              </p>
              {origin && (
                <>
                  <button
                    className="flex h-10 items-center gap-2 rounded-lg bg-brand px-4 text-sm font-medium text-page"
                    onClick={() => {
                      setStatus('loading')
                      setAttempt((n) => n + 1)
                    }}
                  >
                    <RefreshCw size={16} />
                    Reconnect
                  </button>
                  <a
                    className="text-sm text-ink underline underline-offset-4"
                    href={`${origin}/WSP%20Interview%20Prep.html#/${view}`}
                  >
                    Open the full local workspace
                  </a>
                </>
              )}
            </>
          )}
        </div>
      )}
      {origin && (
        <iframe
          key={attempt}
          ref={frame}
          src={`${origin}/coach/?view=${view}`}
          title={`${title} workspace`}
          allow="microphone"
          onLoad={synchronize}
        />
      )}
    </section>
  )
}
