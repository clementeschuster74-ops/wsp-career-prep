import { useCallback, useEffect, useRef, useState } from 'react'
import { navigate } from '@/lib/router'
import { keepFocusOut, loadedModule, whenStalled, workspaceOrigin } from '@/lib/workspace'
import { ReconnectButton, RETRY_SHOWN_MS } from '@/components/shared/ReconnectButton'
import { CoachMark } from '@/components/shared/CoachMark'
import { useRole } from '@/lib/role'
import { COACH_PAGE, coachSettled } from '@/lib/warmModules'
import { takeCoachRequest, type CoachRequest } from '@/lib/coachBridge'

const view = 'coach'
const title = 'Coach'

// Retain the expensive view, but explicitly release microphone/streams when inactive.
export function CoachWorkspace({ active = true }: { active?: boolean }) {
  const origin = workspaceOrigin(window.location)
  const frame = useRef<HTMLIFrameElement>(null)
  const [status, setStatus] = useState<'loading' | 'retrying' | 'ready' | 'unavailable'>(() =>
    origin ? 'loading' : 'unavailable',
  )
  const [attempt, setAttempt] = useState(0)
  // A retry that fails keeps the button working for a moment before the screen says so again
  const retriedAt = useRef(0)
  const failed = () => {
    const set = () => setStatus((s) => (s === 'ready' ? s : 'unavailable'))
    const wait = retriedAt.current + RETRY_SHOWN_MS - Date.now()
    if (wait > 0) window.setTimeout(set, wait)
    else set()
  }
  const retry = () => {
    retriedAt.current = Date.now()
    setStatus('retrying')
    setAttempt((n) => n + 1)
  }
  // Not open, the module stays laid out, unseen and out of reach (`inert`, index.css): its start-up
  // measures and paints itself before it says it's ready, and opening it then takes one frame.
  // `warming` marks one still starting unopened (lib/warmModules, or left mid-load), for the
  // benchmark. A start that failed unseen is tried again when the module is opened.
  const warming = !active && (status === 'loading' || status === 'retrying')
  useEffect(() => (active ? undefined : keepFocusOut(() => frame.current)), [active])
  // Started or failed, the Resume Builder may start in the background next (lib/warmModules).
  useEffect(() => {
    if (status === 'ready' || status === 'unavailable') coachSettled()
  }, [status])
  // The frame reads the app's voice as it starts (lib/coachVoice, a file of its own: no other
  // page needs voice before it is opened), so it mounts once that file is here: at once when it
  // already is (App fetches it ahead). A file that can't be loaded is a start that failed:
  // Reconnect, or opening the Coach, asks for it again.
  const [voice, setVoice] = useState(() => !!window.wspLiveVoice)
  useEffect(() => {
    if (!origin || voice) return
    let live = true
    import('@/lib/coachVoice').then(
      () => live && setVoice(true),
      () => live && failed(),
    )
    return () => {
      live = false
    }
  }, [attempt, origin, voice])
  const [wasActive, setWasActive] = useState(active)
  if (active !== wasActive) {
    setWasActive(active)
    if (active && status === 'unavailable' && origin) {
      setStatus('loading')
      setAttempt((n) => n + 1)
    }
  }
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
  // Once 15 seconds pass with nothing new arriving in the frame, it gets the Reconnect screen
  // (whenStalled, lib/workspace). Saying it's ready stops the count.
  const stopWatch = useRef(() => {})
  // Its own effect: the one below runs again whenever the page or role changes. The count starts
  // over when the frame mounts (the app's voice is here).
  useEffect(() => {
    if (!origin) return
    stopWatch.current = whenStalled(
      () => frame.current,
      () => setStatus((s) => (s === 'ready' ? s : 'unavailable')),
    )
    return stopWatch.current
  }, [attempt, origin, voice])
  useEffect(() => {
    if (!origin) return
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
      stopWatch.current()
      setStatus('ready')
      synchronize()
    }
    window.addEventListener('message', ready)
    const observer = new MutationObserver(synchronize)
    observer.observe(document.documentElement, { attributes: true, attributeFilter: ['class'] })
    return () => {
      window.removeEventListener('message', ready)
      observer.disconnect()
    }
  }, [attempt, origin, synchronize, active])

  return (
    <section
      aria-label={title}
      className="module-workspace @container"
      inert={!active}
      data-warming={warming || undefined}
      data-loading={status !== 'ready' || undefined}
    >
      {status === 'loading' ? (
        <p className="sr-only" role="status">
          Loading the Coach
        </p>
      ) : (
        status !== 'ready' && (
          <div
            className="absolute inset-0 z-10 flex flex-col items-center justify-center gap-4 bg-page px-10 text-center"
            role="status"
          >
            <CoachMark className="size-12" />
            <h1 className="text-2xl font-semibold">{title} is not connected</h1>
            <p className="max-w-lg text-sm leading-6 text-balance text-muted">
              {origin ? (
                <>
                  Open the Wall Street Prep workspace launcher in the interview folder, then
                  reconnect. Your saved work stays on this computer.
                </>
              ) : (
                <>
                  This HTML was opened directly as a file, so its protected module cannot load.
                  Double-click the Wall Street Prep workspace launcher in this folder and use the
                  workspace tab it opens. Your saved work stays on this computer.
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
                <ReconnectButton busy={status === 'retrying'} onClick={retry} />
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
      {origin && voice && (
        <iframe
          key={attempt}
          ref={frame}
          src={origin + COACH_PAGE}
          title={`${title} workspace`}
          allow="microphone; clipboard-write; web-share"
          inert={!active || status !== 'ready'}
          aria-hidden={!active || status !== 'ready'}
          onLoad={() => {
            if (!loadedModule(frame.current, '/coach/embedded.js')) failed()
            synchronize()
          }}
        />
      )}
    </section>
  )
}
