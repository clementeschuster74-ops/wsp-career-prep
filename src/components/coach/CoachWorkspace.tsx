import { useCallback, useEffect, useRef, useState } from 'react'
import { Calculator, RefreshCw } from 'lucide-react'
import { navigate } from '@/lib/router'
import { goToPage } from '@/lib/lastPlace'
import { workspaceOrigin } from '@/lib/workspace'
import { cn } from '@/lib/utils'
import { primaryButton } from '@/components/shared/buttons'
import { CoachMark } from '@/components/shared/CoachMark'
import { Skeleton } from '@/components/shared/Skeleton'
import { useRole } from '@/lib/role'
import { takeCoachRequest, type CoachRequest } from '@/lib/coachBridge'

export type CoachView = 'coach' | 'paper-lbo'
const TITLES = { coach: 'Coach', 'paper-lbo': 'Paper LBO' }

// Retain the expensive view, but explicitly release microphone/streams when inactive.
export function CoachWorkspace({ view, active = true }: { view: CoachView; active?: boolean }) {
  const origin = workspaceOrigin(window.location)
  const frame = useRef<HTMLIFrameElement>(null)
  const [status, setStatus] = useState<'loading' | 'ready' | 'unavailable'>(() =>
    origin ? 'loading' : 'unavailable',
  )
  const [attempt, setAttempt] = useState(0)
  const title = TITLES[view]
  const role = useRole()
  const synchronize = useCallback(() => {
    if (!origin) return
    frame.current?.contentWindow?.postMessage({ type: 'wsp-coach-navigate', view, role }, origin)
    frame.current?.contentWindow?.postMessage({ type: 'wsp-coach-visibility', active }, origin)
    frame.current?.contentWindow?.postMessage(
      {
        type: 'wsp-theme',
        theme: document.documentElement.classList.contains('dark') ? 'dark' : 'light',
      },
      origin,
    )
  }, [view, role, origin, active])
  useEffect(synchronize, [synchronize])
  // A request from elsewhere in the app (lib/coachBridge) is posted once the Coach is ready, then
  // dropped, so a frame reload never sends it again. Until then it stays here, never lost.
  const [request, setRequest] = useState<CoachRequest | null>(null)
  // Hidden (another page is open), it still takes a pin, which changes nothing on screen.
  useEffect(() => {
    if (view !== 'coach' || status === 'loading') return
    const take = () => {
      const taken = takeCoachRequest(active ? undefined : ['pin'])
      if (taken) setRequest(taken)
    }
    take()
    window.addEventListener('wsp-coach-request', take)
    return () => window.removeEventListener('wsp-coach-request', take)
  }, [active, view, status])
  useEffect(() => {
    if (status !== 'ready' || !request || !origin) return
    frame.current?.contentWindow?.postMessage({ type: 'wsp-coach-request', request }, origin)
    setRequest(null)
  }, [status, request, origin])
  // The Paper LBO saves only over what it last read, so once another tab saves, a kept frame
  // shows stale answers and refuses to save. Its own window hears only other tabs' saves (never
  // its own), which mark it stale. It reloads once, a second after the last of them, while hidden
  // or in a background tab; else as soon as it is (leaving it, then coming back, recovers it).
  const stale = useRef(false)
  useEffect(() => {
    const win = frame.current?.contentWindow
    if (view !== 'paper-lbo' || status !== 'ready' || !win) return
    let timer = 0
    const reload = () => {
      if (!stale.current || (active && !document.hidden)) return
      stale.current = false
      setStatus('loading')
      setAttempt((n) => n + 1)
    }
    const mark = (event: StorageEvent) => {
      if (event.key !== null && event.key !== 'wspPaperLbo.v1') return
      stale.current = true
      window.clearTimeout(timer)
      timer = window.setTimeout(reload, 1000)
    }
    reload()
    win.addEventListener('storage', mark)
    document.addEventListener('visibilitychange', reload)
    return () => {
      window.clearTimeout(timer)
      win.removeEventListener('storage', mark)
      document.removeEventListener('visibilitychange', reload)
    }
  }, [view, status, active])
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
        if (active && view === 'coach') navigate('/mock-interviews/new')
        return
      }
      if (event.data.type === 'wsp-paper-lbo-back') {
        if (active && view === 'paper-lbo') goToPage('question-bank', 'paper-lbo')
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
  }, [attempt, origin, synchronize, view, active])

  return (
    <section
      aria-label={title}
      className="module-workspace @container"
      hidden={!active}
      inert={!active}
      data-loading={status !== 'ready' || undefined}
    >
      {status === 'loading' && view === 'coach' ? (
        <div className="coach-loading-skeleton" role="status" aria-label="Loading Coach">
          <div className="coach-skeleton-rail" aria-hidden="true">
            <i />
            <i />
            <i />
          </div>
          <div className="coach-skeleton-content" aria-hidden="true">
            <div className="coach-skeleton-heading" />
            <div className="coach-skeleton-description" />
            <div className="coach-skeleton-composer" />
          </div>
        </div>
      ) : status === 'loading' ? (
        // The case card as it lands: title, narrative, the estimates, then the actions.
        <Skeleton
          label="Loading Paper LBO"
          className="absolute inset-x-2.5 top-2.5 mx-auto max-w-[820px] rounded-xl border border-card-border p-4 @min-[381px]:p-5 @min-[761px]:inset-x-4 @min-[761px]:top-4 @min-[761px]:px-8 @min-[761px]:py-7"
          bars={[
            'mt-1 h-7 w-28',
            'mt-5 h-5 max-w-[648px]',
            'mt-2.5 h-5 max-w-[648px]',
            'mt-2.5 h-5 w-2/5',
            'mt-12 h-11',
            'mt-28 h-10 w-64 max-w-full',
            'mt-4 h-10 w-28',
          ]}
        />
      ) : (
        status === 'unavailable' && (
          <div
            className="absolute inset-0 z-10 flex flex-col items-center justify-center gap-4 bg-page px-10 text-center"
            role="status"
          >
            {view === 'coach' ? (
              <CoachMark className="size-12" />
            ) : (
              <Calculator
                aria-hidden="true"
                className="size-12 text-icon-muted"
                strokeWidth={1.5}
              />
            )}
            <h1 className="text-2xl font-semibold">{title} is not connected</h1>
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
            {request?.kind === 'ask' && (
              <figure className="w-full max-w-md text-left text-sm">
                <figcaption className="text-muted">
                  {origin ? 'Not sent yet. It goes to the Coach when it reconnects:' : 'Not sent:'}
                </figcaption>
                <blockquote className="mt-2 max-h-40 overflow-auto rounded-lg border border-card-border bg-surface p-3 whitespace-pre-wrap">
                  {request.text}
                </blockquote>
              </figure>
            )}
            {origin && (
              <>
                <button
                  className={cn(primaryButton, 'min-h-11 gap-2 px-4 text-sm')}
                  onClick={() => {
                    setStatus('loading')
                    setAttempt((n) => n + 1)
                  }}
                >
                  <RefreshCw size={16} />
                  Reconnect
                </button>
                <a
                  className="inline-flex min-h-11 items-center text-sm text-ink underline underline-offset-4"
                  href={`${origin}/WSP%20Interview%20Prep.html#/${view}`}
                >
                  Open the full local workspace
                </a>
              </>
            )}
          </div>
        )
      )}
      {origin && (
        <iframe
          key={attempt}
          ref={frame}
          src={`${origin}/coach/?view=${view}`}
          title={`${title} workspace`}
          allow="microphone"
          inert={!active || status !== 'ready'}
          aria-hidden={!active || status !== 'ready'}
          onLoad={synchronize}
        />
      )}
    </section>
  )
}
