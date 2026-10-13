import { useCallback, useEffect, useRef, useState } from 'react'
import { RefreshCw } from 'lucide-react'
import { navigate } from '@/lib/router'
import { loadedModule, workspaceOrigin } from '@/lib/workspace'
import { cn } from '@/lib/utils'
import { primaryButton } from '@/components/shared/buttons'
import { CoachMark } from '@/components/shared/CoachMark'
import { useRole } from '@/lib/role'
import { takeCoachRequest, type CoachRequest } from '@/lib/coachBridge'

const view = 'coach'
const title = 'Coach'

// Retain the expensive view, but explicitly release microphone/streams when inactive.
export function CoachWorkspace({ active = true }: { active?: boolean }) {
  const origin = workspaceOrigin(window.location)
  const frame = useRef<HTMLIFrameElement>(null)
  const [status, setStatus] = useState<'loading' | 'ready' | 'unavailable'>(() =>
    origin ? 'loading' : 'unavailable',
  )
  const [attempt, setAttempt] = useState(0)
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
  }, [role, origin, active])
  useEffect(synchronize, [synchronize])
  // A request from elsewhere in the app (lib/coachBridge) is posted once the Coach is ready, then
  // dropped, so a frame reload never sends it again. Until then it stays here, never lost.
  const [request, setRequest] = useState<CoachRequest | null>(null)
  // Hidden (another page is open), it still takes a pin, which changes nothing on screen.
  useEffect(() => {
    if (status === 'loading') return
    const take = () => {
      const taken = takeCoachRequest(active ? undefined : ['pin'])
      if (taken) setRequest(taken)
    }
    take()
    window.addEventListener('wsp-coach-request', take)
    return () => window.removeEventListener('wsp-coach-request', take)
  }, [active, status])
  useEffect(() => {
    if (status !== 'ready' || !request || !origin) return
    frame.current?.contentWindow?.postMessage({ type: 'wsp-coach-request', request }, origin)
    // oxlint-disable-next-line react/set-state-in-effect -- posted to the frame (an external system) only once it's ready, then dropped so a reload never resends it
    setRequest(null)
  }, [status, request, origin])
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
        !['wsp-coach-ready', 'wsp-coach-start-mock'].includes(event.data?.type)
      )
        return
      if (event.data.type === 'wsp-coach-start-mock') {
        if (active) navigate('/mock-interviews/new')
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
  }, [attempt, origin, synchronize, active])

  return (
    <section
      aria-label={title}
      className="module-workspace @container"
      hidden={!active}
      inert={!active}
      data-loading={status !== 'ready' || undefined}
    >
      {status === 'loading' ? (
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
      ) : (
        status === 'unavailable' && (
          <div
            className="absolute inset-0 z-10 flex flex-col items-center justify-center gap-4 bg-page px-10 text-center"
            role="status"
          >
            <CoachMark className="size-12" />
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
          allow="microphone; clipboard-write; web-share"
          inert={!active || status !== 'ready'}
          aria-hidden={!active || status !== 'ready'}
          onLoad={() => {
            if (!loadedModule(frame.current, '/coach/embedded.js'))
              setStatus((s) => (s === 'loading' ? 'unavailable' : s))
            synchronize()
          }}
        />
      )}
    </section>
  )
}
