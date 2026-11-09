// A setting kept in localStorage and changed in another tab: runs `reload` (read the key again),
// then tells the `listeners` watching it. A change to any other key is not for it; a null key
// means every key was cleared.
export function syncAcrossTabs(
  key: string,
  reload: () => void,
  listeners: ReadonlySet<() => void>,
) {
  if (typeof window === 'undefined') return
  window.addEventListener('storage', (e) => {
    if (e.key !== key && e.key !== null) return
    reload()
    listeners.forEach((l) => l())
  })
}
