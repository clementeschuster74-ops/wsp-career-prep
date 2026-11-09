import { useMemo, useSyncExternalStore } from 'react'

// A minimal router over the browser's History API: the URL is the source of truth for what's on
// screen, so reload, Back/Forward, and shared links all land in the same place. The prototype's
// needs are small enough (a handful of paths plus query params) not to need a routing library.
const listeners = new Set<() => void>()
const notify = () => listeners.forEach((l) => l())
window.addEventListener('popstate', notify)
window.addEventListener('hashchange', notify)

const subscribe = (listener: () => void) => {
  listeners.add(listener)
  return () => listeners.delete(listener)
}
// The single-file build (opened as a file, or served as the standalone build) keeps its address in
// the hash, since a file can't serve other paths.
export const fileMode = () =>
  window.location.protocol === 'file:' || import.meta.env.MODE === 'standalone'
const current = () =>
  fileMode()
    ? window.location.hash.slice(1) || '/home'
    : window.location.pathname + window.location.search

export const currentUrl = () => new URL(current(), 'https://local.invalid')

// `replace` swaps the current history entry instead of adding one: for filter toggles, typing,
// and stepping between questions, so Back returns to the previous page rather than every tweak.
// `state` rides along on the entry (e.g. to know a question was opened from the list).
export function navigate(to: string, opts: { replace?: boolean; state?: unknown } = {}) {
  if (to === current() && !opts.state) return
  if (fileMode()) {
    if (opts.replace) window.location.replace(`#${to}`)
    else window.location.hash = to
    window.history.replaceState(opts.state ?? null, '')
  } else {
    window.history[opts.replace ? 'replaceState' : 'pushState'](opts.state ?? null, '', to)
  }
  notify()
}

export function useLocation() {
  const href = useSyncExternalStore(subscribe, current)
  return useMemo(() => {
    const url = new URL(href, 'https://local.invalid')
    return { path: url.pathname, params: url.searchParams }
  }, [href])
}

export const historyState = () => window.history.state as Record<string, unknown> | null

// Opens a page from Home, marking its history entry so the page's back button (Breadcrumb) returns
// to Home rather than to its own section.
export const navigateFromHome = (to: string) => navigate(to, { state: { fromHome: true } })
