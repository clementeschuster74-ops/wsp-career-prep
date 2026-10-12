import { useEffect, useRef, useState } from 'react'
import { navigate } from '@/lib/router'
import { loadedModule, workspaceOrigin } from '@/lib/workspace'
import { cn } from '@/lib/utils'
import { primaryButton } from '@/components/shared/buttons'
import { FileText, RefreshCw } from 'lucide-react'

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
  const [status, setStatus] = useState<'loading' | 'ready' | 'unavailable'>(() =>
    origin ? 'loading' : 'unavailable',
  )
  const [attempt, setAttempt] = useState(0)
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

  useEffect(() => {
    if (!origin) return
    const timer = window.setTimeout(
      () => setStatus((s) => (s === 'ready' ? s : 'unavailable')),
      15000,
    )
    const ready = (event: MessageEvent) => {
      if (event.origin !== origin || event.source !== frame.current?.contentWindow) return
      if (event.data?.type === 'wsp-resume-ready') {
        window.clearTimeout(timer)
        setStatus('ready')
        sendTheme()
        sendActive()
        sendView()
      } else if (event.data?.type === 'wsp-resume-failed') {
        window.clearTimeout(timer)
        setStatus('unavailable')
      } else if (
        event.data?.type === 'wsp-resume-view' &&
        activeRef.current &&
        ['resume', 'networking'].includes(event.data.view)
      ) {
        const id = event.data.requestId
        if (id === undefined ? pendingRequest.current !== null : id !== pendingRequest.current)
          return
        pendingRequest.current = null
        window.clearTimeout(timer)
        setStatus('ready')
        if (event.data.view !== viewRef.current)
          navigate(event.data.view === 'networking' ? '/networking' : '/resume-builder', {
            replace: true,
          })
      }
    }
    window.addEventListener('message', ready)
    const observer = new MutationObserver(sendTheme)
    observer.observe(document.documentElement, { attributes: true, attributeFilter: ['class'] })
    return () => {
      window.clearTimeout(timer)
      window.removeEventListener('message', ready)
      observer.disconnect()
    }
  }, [attempt, origin])

  return (
    <section hidden={!active} aria-label={title} className="resume-workspace">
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
          {status === 'unavailable' && (
            <>
              <p className="max-w-md text-sm leading-6 text-muted">
                {hosted ? (
                  <>
                    The editor did not finish opening. Retry, or open it directly. Your saved work
                    is unchanged.
                  </>
                ) : origin ? (
                  <>
                    Open “Start WSP Workspace.command” in the interview folder, then reconnect. Your
                    saved resumes remain on this computer.
                  </>
                ) : (
                  <>
                    This HTML was opened directly as a file, so its protected editor cannot load.
                    Double-click “Start WSP Workspace.command” in this folder and use the workspace
                    tab it opens. Your saved resumes remain on this computer.
                  </>
                )}
              </p>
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
      {resumeUrl && (
        <iframe
          key={attempt}
          ref={frame}
          src={resumeUrl}
          title="Resume Builder workspace"
          allow="microphone"
          onLoad={() => {
            if (!loadedModule(frame.current, 'embedded.mjs'))
              setStatus((s) => (s === 'loading' ? 'unavailable' : s))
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
