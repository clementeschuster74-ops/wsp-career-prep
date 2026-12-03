import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import './index.css'
import { Crashed } from '@/components/Crashed'
import { Welcome } from '@/components/Welcome'
import '@/lib/landing'
import { lazyPage } from '@/lib/lazyPage'

// The app is a file of its own, asked for as this one starts (and the page the visit lands on
// with it: lib/landing): the log-in paints without waiting for it, and it is usually here by the
// time the student is through.
const App = lazyPage(() => import('./App.tsx').then((m) => m.default))
void App.preload()

// An error nothing catches unmounts the app, which left a blank page. A tab left open across a
// deploy can ask for a page file the new build replaced: that reloads once per build to get the
// current files. Anything else, or a reload already tried, shows Crashed with a way back.
// Only a build fires vite:preloadError, so development keeps React's default handler.
const chunkErrors = new WeakSet<object>()
window.addEventListener('vite:preloadError', (event) => {
  const error = (event as Event & { payload?: unknown }).payload
  if (error instanceof Object) chunkErrors.add(error)
})
const reloadOnce = () => {
  try {
    // Every build already reloaded for, so builds served in turn during a deploy stop too.
    const tried = sessionStorage.getItem('chunk-reload')
    if (tried?.split(' ').includes(import.meta.url)) return false
    sessionStorage.setItem('chunk-reload', tried ? `${tried} ${import.meta.url}` : import.meta.url)
  } catch {
    return false // Storage blocked: nothing would stop a reload loop, so don't reload.
  }
  location.reload()
  return true
}
const onUncaughtError = (error: unknown) => {
  reportError(error) // React's production default.
  if (error instanceof Object && chunkErrors.has(error) && reloadOnce()) return
  root.render(<Crashed error={error} />)
}

// iOS keeps the page's size when the keyboard opens and shows only part of it. Full-screen panels
// size to that visible part (index.css) so their header and composer both stay in view.
const viewport = window.visualViewport
if (viewport) {
  const fit = () => {
    document.documentElement.style.setProperty('--vv-top', `${viewport.offsetTop}px`)
    document.documentElement.style.setProperty('--vv-height', `${viewport.height}px`)
  }
  viewport.addEventListener('resize', fit)
  viewport.addEventListener('scroll', fit)
  fit()
}

const root = createRoot(
  document.getElementById('root')!,
  import.meta.env.DEV ? undefined : { onUncaughtError },
)
root.render(
  <StrictMode>
    <Welcome>
      <App />
    </Welcome>
  </StrictMode>,
)
