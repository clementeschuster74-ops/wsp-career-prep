export function workspaceOrigin(location: Pick<Location, 'origin' | 'protocol'>): string | null {
  return location.protocol === 'file:' ? null : location.origin
}

// Settles once a module's frame has said it is showing (the Coach that it is ready, the Resume
// Builder's frame which of its two views it shows, which it says after it is ready and again after
// a switch to Networking) or that it failed, or after `limit` ms; at once where there is no
// workspace to start one. A module starts on the app's own thread (its frame is same-origin) and
// downloads on the app's line, so on a visit that lands on a module's page whatever can wait (the
// other pages' files, App.tsx) waits for this. Listened for from the start: a module can say so
// before anyone asks. A workspace that does not answer is waited for until the limit.
const moduleSaid = new Promise<void>((resolve) => {
  const said = (event: MessageEvent) => {
    if (
      event.origin !== window.location.origin ||
      !['wsp-coach-ready', 'wsp-resume-view', 'wsp-resume-failed'].includes(event.data?.type)
    )
      return
    window.removeEventListener('message', said)
    resolve()
  }
  window.addEventListener('message', said)
})
export function moduleReady(limit = 30000): Promise<void> {
  if (!workspaceOrigin(window.location)) return Promise.resolve()
  return Promise.race([
    moduleSaid,
    new Promise<void>((resolve) => window.setTimeout(resolve, limit)),
  ])
}

// Whether a module's frame loaded the module itself, marked by its adapter script, rather than an
// error page because the local workspace isn't running. Lets the frame say so at once instead of
// after the 15-second wait.
export function loadedModule(frame: HTMLIFrameElement | null, adapter: string): boolean {
  return !!frame?.contentDocument?.querySelector(`script[src="${adapter}"]`)
}

// How much of a module's frame has arrived: the text of its page parsed so far plus the files its
// page has finished loading. 0 before the page starts to arrive and when it can't be read. The
// module's own requests (`fetch`) don't count: one it keeps retrying is not a download coming in.
function loadProgress(frame: HTMLIFrameElement | null): number {
  try {
    const page = frame?.contentDocument
    if (!page || page.URL === 'about:blank') return 0
    const files = frame?.contentWindow?.performance.getEntriesByType?.('resource') ?? []
    return (
      (page.documentElement?.textContent?.length ?? 0) +
      files.filter(
        (file) => !/fetch|xmlhttprequest/.test((file as PerformanceResourceTiming).initiatorType),
      ).length
    )
  } catch {
    return 0
  }
}

// Calls `stalled` once 15 seconds pass with nothing new arriving in a module's frame, looked at
// every 5. More arriving is a slow connection, not a failure: the Coach takes over a minute on
// slow 4G, and the Resume Builder's code is still coming in 15 seconds after its page's `load`
// (measured). One large file shows nothing until it is whole (the Coach's script, where the build
// made it a file: 1.5 MB as sent), so while the page is still loading the workspace is asked for
// the page's headers first: an answer is a slow download, and the wait starts over. The frame
// stops this when it says it's ready. Returns the stop.
export function whenStalled(
  frame: () => HTMLIFrameElement | null,
  stalled: () => void,
): () => void {
  let seen = 0
  let still = 0
  let on = true
  const stop = () => {
    on = false
    window.clearInterval(timer)
  }
  // Not once stopped: an answer may come after the frame said it was ready.
  const failed = () => {
    if (!on) return
    stop()
    stalled()
  }
  const timer = window.setInterval(() => {
    const arrived = loadProgress(frame())
    if (arrived > seen) {
      seen = arrived
      still = 0
    } else if (++still === 3) {
      still = 0
      const page = frame()?.contentDocument
      if (!arrived || !page || page.readyState === 'complete') return failed()
      fetch(page.URL, {
        method: 'HEAD',
        cache: 'no-store',
        signal: AbortSignal.timeout(10000),
      }).then((answer) => answer.ok || failed(), failed)
    }
  }, 5000)
  return stop
}

// Keeps the keyboard out of a module that isn't open. The Resume Builder focuses its library as it
// starts, and `inert` on the frame doesn't stop that: focus would leave whatever the student is
// using for a frame they can't see. It goes straight back to the control they were in, or to the
// page if they had left it (a tap elsewhere). Returns the undo.
export function keepFocusOut(frame: () => HTMLIFrameElement | null): () => void {
  let held: Element | null = document.activeElement
  let on = true
  const hold = (event: FocusEvent) => {
    if (event.target !== frame()) held = event.target as Element
  }
  // Focus that left for the page itself is no longer held. Checked a moment later: focus taken by
  // the frame leaves the same way first.
  const left = () => {
    window.setTimeout(() => {
      if (document.activeElement === document.body) held = null
    })
  }
  // A moment later too: handed back while the frame is still taking it, the page would show the
  // focus where it was and the keys would still go to the frame.
  const giveBack = () => {
    window.setTimeout(() => {
      const taker = frame()
      if (!on || document.activeElement !== taker) return
      if (held instanceof HTMLElement && held.isConnected) held.focus({ preventScroll: true })
      if (document.activeElement === taker) taker?.blur()
    })
  }
  document.addEventListener('focusin', hold)
  document.addEventListener('focusout', left)
  window.addEventListener('blur', giveBack)
  return () => {
    on = false
    document.removeEventListener('focusin', hold)
    document.removeEventListener('focusout', left)
    window.removeEventListener('blur', giveBack)
  }
}
