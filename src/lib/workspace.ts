export function workspaceOrigin(location: Pick<Location, 'origin' | 'protocol'>): string | null {
  return location.protocol === 'file:' ? null : location.origin
}

// Whether a module's frame loaded the module itself, marked by its adapter script, rather than an
// error page because the local workspace isn't running. Lets the frame say so at once instead of
// after the 15-second wait.
export function loadedModule(frame: HTMLIFrameElement | null, adapter: string): boolean {
  return !!frame?.contentDocument?.querySelector(`script[src="${adapter}"]`)
}

// How much of a module's frame has arrived: the text of its page parsed so far plus the files it
// has finished fetching. 0 before the page starts to arrive and when it can't be read. A count that
// grew since the last look is a slow connection, not a failure: the 9 MB Coach takes over a minute
// on slow 4G, and the Resume Builder's code is still coming in 15 seconds after its page's `load`
// (measured), both far past the 15 quiet seconds a frame gets to say it's ready (the frames' `watch`).
export function loadProgress(frame: HTMLIFrameElement | null): number {
  try {
    const page = frame?.contentDocument
    if (!page || page.URL === 'about:blank') return 0
    return (
      (page.documentElement?.textContent?.length ?? 0) +
      (frame?.contentWindow?.performance.getEntriesByType?.('resource').length ?? 0)
    )
  } catch {
    return 0
  }
}

// Keeps the keyboard out of a module that isn't open. The Resume Builder focuses its library as it
// starts, and `inert` on the frame doesn't stop that: focus would leave whatever the student is
// using for a frame they can't see. It goes straight back to where it was. Returns the undo.
export function keepFocusOut(frame: () => HTMLIFrameElement | null): () => void {
  let held = document.activeElement
  const hold = (event: FocusEvent) => {
    if (event.target !== frame()) held = event.target as Element
  }
  const giveBack = () => {
    if (document.activeElement !== frame()) return
    if (held instanceof HTMLElement && held.isConnected) held.focus({ preventScroll: true })
    else frame()?.blur()
  }
  document.addEventListener('focusin', hold)
  window.addEventListener('blur', giveBack)
  return () => {
    document.removeEventListener('focusin', hold)
    window.removeEventListener('blur', giveBack)
  }
}
