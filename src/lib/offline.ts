import { fileMode } from './currentUrl'
import { reloadOnce } from './reloadOnce'

// The service worker (public/sw.js) keeps the app's page and built files in this browser, so a
// later visit opens from them at once, online or not. Only a served build has one: not
// development, not the one-file build.
const worker = () =>
  import.meta.env.PROD && !fileMode() && 'serviceWorker' in navigator
    ? navigator.serviceWorker
    : undefined

// The worker opens a visit from the build it kept and says so when the server has a newer one,
// by then kept in its place. A page nobody has touched yet reloads into it; one in use is left
// alone, and its next visit has it. Once per build, as for a replaced file (lib/reloadOnce).
// Touched: a tap, a key, the wheel, or the keyboard gone elsewhere (blur), which is all this
// window sees of someone working in an embedded module's frame.
// Where the workspace asks for its password again, the worker has stepped aside and every page
// reloads into the browser's own prompt.
export function followNewBuild() {
  let touched = false
  for (const type of ['pointerdown', 'keydown', 'wheel', 'blur'])
    addEventListener(type, () => (touched = true), { capture: true, once: true, passive: true })
  worker()?.addEventListener('message', ({ data }) => {
    if (data === 'locked') location.reload()
    else if (data === 'updated' && !touched) reloadOnce()
  })
}

// Registered once the first screen and the background fetch of the other pages are done, so it
// takes nothing from either. A first visit loaded its files before the worker was there: it is
// told which, and keeps them from the browser's cache.
export function keepOffline() {
  const workers = worker()
  if (!workers) return
  const kept = workers.controller
  void workers
    .register('/sw.js')
    .then(() => workers.ready)
    .then(({ active }) => {
      if (!kept) active?.postMessage(performance.getEntriesByType('resource').map((e) => e.name))
    })
    .catch(() => {}) // No worker (private browsing, storage blocked): the app works without one.
}
