import { useEffect, useRef, useState } from 'react'
import { flushSync } from 'react-dom'
import { navigate } from '@/lib/router'
import { keepFocusOut, loadedModule, whenStalled, workspaceOrigin } from '@/lib/workspace'
import { currentGoals, daysUntil, MAX_BANK, type Goals } from '@/lib/goals'
import { currentRole } from '@/lib/role'
import { currentProgress } from '@/data/progress'
import { ReconnectButton, RETRY_SHOWN_MS } from '@/components/shared/ReconnectButton'
import { FileText } from 'lucide-react'

// A saved job moved to Interviewing in the Resume Builder sets the Progress interview date and bank:
// a real calendar date, today or later, and the job's company.
function interviewGoals({ date, company }: { date?: unknown; company?: unknown }): Goals | null {
  if (typeof date !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(date)) return null
  if (typeof company !== 'string' || !company.trim()) return null
  const [y, m, d] = date.split('-').map(Number)
  const day = new Date(y, m - 1, d)
  if (day.getFullYear() !== y || day.getMonth() !== m - 1 || day.getDate() !== d) return null
  if (daysUntil(date) < 0) return null
  return { ...currentGoals(), interviewDate: date, bank: company.trim().slice(0, MAX_BANK) }
}

export function ResumeBuilder({
  active,
  view = 'resume',
}: {
  active: boolean
  view?: 'resume' | 'networking'
}) {
  const origin = workspaceOrigin(window.location)
  const hosted = window.location.protocol === 'https:'
  const frame = useRef<HTMLIFrameElement>(null)
  // The opening theme rides in the URL so the editor paints in it; later changes are posted.
  const [resumeUrl] = useState(() =>
    origin
      ? `${origin}/resume-builder/?theme=${document.documentElement.classList.contains('dark') ? 'dark' : 'light'}`
      : null,
  )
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
  // Opened on a view it may not be showing (Networking, when it started or was left on resumes, or
  // was still switching when the student left), the frame stays unseen until it answers, so the
  // other view never shows first. It rests on a view when that is both the one it was last asked
  // for and the one it last said it shows. Two seconds without an answer and it shows as it is,
  // where the student can finish an open edit.
  const [asked, setAsked] = useState<'resume' | 'networking'>('resume')
  const [frameView, setFrameView] = useState<'resume' | 'networking'>('resume')
  const [held, setHeld] = useState(active && view !== 'resume')
  useEffect(() => {
    if (!held || status !== 'ready') return
    const timer = window.setTimeout(() => setHeld(false), 2000)
    return () => window.clearTimeout(timer)
  }, [held, status])
  const [wasActive, setWasActive] = useState(active)
  if (active !== wasActive) {
    setWasActive(active)
    setHeld(active && (frameView !== view || asked !== view))
    if (active && status === 'unavailable' && origin) {
      setStatus('loading')
      setAttempt((n) => n + 1)
    }
  }
  if (active && asked !== view) setAsked(view)
  const title = view === 'networking' ? 'Networking' : 'Resume Builder'
  const activeRef = useRef(active)
  const viewRef = useRef(view)
  const requestSequence = useRef(0)
  const pendingRequest = useRef<number | null>(null)
  const sendView = () => {
    if (!origin || !activeRef.current) return
    pendingRequest.current = ++requestSequence.current
    frame.current?.contentWindow?.postMessage(
      { type: 'wsp-resume-navigate', view: viewRef.current, requestId: pendingRequest.current },
      origin,
    )
  }
  const sendActive = () =>
    origin &&
    frame.current?.contentWindow?.postMessage(
      { type: 'wsp-workspace-active', active: activeRef.current },
      origin,
    )
  useEffect(() => {
    activeRef.current = active
    viewRef.current = view
    sendView()
    sendActive()
    // oxlint-disable-next-line react-hooks/exhaustive-deps -- the senders only read refs; as deps they would re-post on every render
  }, [active, view])
  const sendTheme = () =>
    origin &&
    frame.current?.contentWindow?.postMessage(
      {
        type: 'wsp-theme',
        theme: document.documentElement.classList.contains('dark') ? 'dark' : 'light',
      },
      origin,
    )

  // Once 15 seconds pass with nothing new arriving in the frame, it gets the Reconnect screen
  // (whenStalled, lib/workspace). Saying it's ready stops the count.
  const stopWatch = useRef(() => {})
  // The frame says which view it shows: unasked when the student changes it there, or in answer
  // to a request. An answer is heard twice, in the frame and then as its posted copy, which is
  // dropped; so is an answer to a request that is no longer the latest.
  const answeredRequest = useRef(0)
  const answered = (data?: { view?: unknown; requestId?: unknown } | null) => {
    if (data?.view !== 'resume' && data?.view !== 'networking') return
    const id = data.requestId
    if (typeof id === 'number') {
      if (id <= answeredRequest.current) return
      answeredRequest.current = id
    }
    setFrameView(data.view)
    if (!activeRef.current) return
    if (id === undefined ? pendingRequest.current !== null : id !== pendingRequest.current) return
    pendingRequest.current = null
    stopWatch.current()
    setStatus('ready')
    setHeld(false)
    if (data.view !== viewRef.current)
      navigate(data.view === 'networking' ? '/networking' : '/resume-builder', { replace: true })
  }
  useEffect(() => {
    if (!origin) return
    stopWatch.current = whenStalled(
      () => frame.current,
      () => setStatus((s) => (s === 'ready' ? s : 'unavailable')),
    )
    const ready = (event: MessageEvent) => {
      if (event.origin !== origin || event.source !== frame.current?.contentWindow) return
      if (event.data?.type === 'wsp-resume-ready') {
        stopWatch.current()
        setStatus('ready')
        sendTheme()
        sendActive()
        sendView()
      } else if (event.data?.type === 'wsp-resume-interview-date') {
        // The planner loads with the Progress page; saving the goals rebuilds the plan to this date.
        // Goals are read after the import so a save made meanwhile isn't overwritten.
        import('@/data/plan')
          .then(({ saveGoals }) => {
            const next = interviewGoals(event.data)
            if (!next) return
            saveGoals(currentGoals(), next, currentRole(), currentProgress())
            frame.current?.contentWindow?.postMessage(
              { type: 'wsp-interview-date-saved', date: next.interviewDate },
              origin,
            )
          })
          .catch(() => {})
      } else if (event.data?.type === 'wsp-resume-failed') {
        stopWatch.current()
        failed()
      } else if (event.data?.type === 'wsp-resume-view') answered(event.data)
    }
    window.addEventListener('message', ready)
    const observer = new MutationObserver(sendTheme)
    observer.observe(document.documentElement, { attributes: true, attributeFilter: ['class'] })
    return () => {
      stopWatch.current()
      window.removeEventListener('message', ready)
      observer.disconnect()
    }
    // oxlint-disable-next-line react-hooks/exhaustive-deps -- as deps the senders and failed would re-add the listener and restart the stall count on every render
  }, [attempt, origin])

  return (
    <section
      inert={!active}
      data-warming={warming || undefined}
      data-held={held || undefined}
      aria-label={title}
      className="resume-workspace"
    >
      {status !== 'ready' && (
        <div
          className="absolute inset-0 z-10 flex flex-col items-center justify-center gap-4 bg-page px-10 text-center"
          role="status"
        >
          <FileText className="size-8 text-muted" aria-hidden="true" />
          <h1 className="text-2xl font-semibold">
            {status === 'loading'
              ? `Opening ${title}…`
              : hosted
                ? `${title} couldn’t finish opening`
                : `${title} is not connected`}
          </h1>
          {status !== 'loading' && (
            <>
              <p className="max-w-lg text-sm leading-6 text-balance text-muted">
                {hosted ? (
                  <>
                    The editor did not finish opening. Retry, or open it directly. Your saved work
                    is unchanged.
                  </>
                ) : origin ? (
                  <>
                    Open the Wall Street Prep workspace launcher in the interview folder, then
                    reconnect. Your saved resumes remain on this computer.
                  </>
                ) : (
                  <>
                    This HTML was opened directly as a file, so its protected editor cannot load.
                    Double-click the Wall Street Prep workspace launcher in this folder and use the
                    workspace tab it opens. Your saved resumes remain on this computer.
                  </>
                )}
              </p>
              {origin && (
                <>
                  <ReconnectButton busy={status === 'retrying'} onClick={retry} />
                  <a
                    className="inline-flex min-h-11 items-center text-sm text-ink underline underline-offset-4"
                    href={
                      hosted
                        ? `${origin}/resume-builder/`
                        : `${origin}/WSP%20Interview%20Prep.html#/${view === 'networking' ? 'networking' : 'resume-builder'}`
                    }
                  >
                    {hosted ? 'Open editor directly' : 'Open the full local workspace'}
                  </a>
                </>
              )}
            </>
          )}
        </div>
      )}
      {status === 'ready' && held && (
        <p className="sr-only" role="status">
          Opening {title}
        </p>
      )}
      {resumeUrl && (
        <iframe
          key={attempt}
          ref={frame}
          src={resumeUrl}
          title="Resume Builder workspace"
          allow="microphone"
          onLoad={() => {
            // The frame's answer, heard as it is given and applied at once, so the paint that
            // follows the switch already shows the frame. Its posted copy (above) arrives after
            // that paint, a tenth of a second later on a phone, and is then an old answer. An
            // error page in the frame is another origin's and can't be listened to.
            if (loadedModule(frame.current, 'embedded.mjs'))
              frame.current?.contentWindow?.addEventListener('wsp-resume-view', (event) =>
                flushSync(() => answered((event as CustomEvent).detail)),
              )
            else failed()
            sendTheme()
            sendActive()
            sendView()
          }}
          style={{ width: '100%', height: '100%', border: 0, display: 'block' }}
        />
      )}
    </section>
  )
}
