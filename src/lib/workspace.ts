export function workspaceOrigin(location: Pick<Location, 'origin' | 'protocol'>): string | null {
  return location.protocol === 'file:' ? null : location.origin
}
