export function workspaceOrigin(location: Pick<Location, 'origin' | 'protocol'>): string | null {
  return location.protocol === 'file:' ? null : location.origin
}

// Whether a module's frame loaded the module itself, marked by its adapter script, rather than an
// error page because the local workspace isn't running. Lets the frame say so at once instead of
// after the 15-second wait.
export function loadedModule(frame: HTMLIFrameElement | null, adapter: string): boolean {
  return !!frame?.contentDocument?.querySelector(`script[src="${adapter}"]`)
}
