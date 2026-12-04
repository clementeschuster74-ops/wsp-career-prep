import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { Crashed } from '@/components/Crashed'
import { Welcome } from '@/components/Welcome'
import { landing } from '@/lib/landing'
import { lazyPage } from '@/lib/lazyPage'
import { reloadOnce } from '@/lib/reloadOnce'

// The app is a file of its own, asked for as this one starts (and the page the visit lands on
// with it: lib/landing) unless boot.ts already has: the log-in paints without waiting for it, and
// it is usually here by the time the student is through.
const App = lazyPage(() => import('./App.tsx').then((m) => m.default))
// A failed request is asked for again, and reported, when the app renders (lib/lazyPage).
void App.preload().catch(() => {})
void landing()

// An error nothing catches unmounts the app, which left a blank page. A tab left open across a
// deploy can ask for a page file the new build replaced: that reloads once per build to get the
// current files. Anything else, or a reload already tried, shows Crashed with a way back.
// Only a build fires vite:preloadError, so development keeps React's default handler.
const chunkErrors = new WeakSet<object>()
window.addEventListener('vite:preloadError', (event) => {
  const error = (event as Event & { payload?: unknown }).payload
  if (error instanceof Object) chunkErrors.add(error)
})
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
