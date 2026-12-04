export function workspaceOrigin(location: Pick<Location, 'origin' | 'protocol'>): string | null {
  return location.protocol === 'file:' ? null : location.origin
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
// every 5. More arriving is a slow connection, not a failure: the 9 MB Coach takes over a minute on
// slow 4G, and the Resume Builder's code is still coming in 15 seconds after its page's `load`
// (measured). The frame stops this when it says it's ready. Returns the stop.
export function whenStalled(
  frame: () => HTMLIFrameElement | null,
  stalled: () => void,
): () => void {
  let seen = 0
  let still = 0
  const timer = window.setInterval(() => {
    const arrived = loadProgress(frame())
    if (arrived > seen) {
      seen = arrived
      still = 0
    } else if (++still === 3) {
      window.clearInterval(timer)
      stalled()
    }
  }, 5000)
  return () => window.clearInterval(timer)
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
