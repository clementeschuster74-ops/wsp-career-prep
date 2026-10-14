import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import './index.css'
import App from './App.tsx'
import { Welcome } from '@/components/Welcome'

// A tab left open across a deploy can ask for a page file the new build replaced, and that error
// unmounts the app. Reload once per build to get the current files; nothing is stored otherwise.
// Only a build fires vite:preloadError, so development keeps React's default handler.
const chunkErrors = new WeakSet<object>()
window.addEventListener('vite:preloadError', (event) => {
  const error = (event as Event & { payload?: unknown }).payload
  if (error instanceof Object) chunkErrors.add(error)
})
const onUncaughtError = (error: unknown) => {
  reportError(error) // React's production default.
  if (!(error instanceof Object && chunkErrors.has(error))) return // Only the failed page file itself.
  try {
    // Every build already reloaded for, so builds served in turn during a deploy stop too.
    const tried = sessionStorage.getItem('chunk-reload')
    if (tried?.split(' ').includes(import.meta.url)) return
    sessionStorage.setItem('chunk-reload', tried ? `${tried} ${import.meta.url}` : import.meta.url)
  } catch {
    return // Storage blocked: nothing would stop a reload loop, so don't reload.
  }
  location.reload()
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

createRoot(
  document.getElementById('root')!,
  import.meta.env.DEV ? undefined : { onUncaughtError },
).render(
  <StrictMode>
    <Welcome>
      <App />
    </Welcome>
  </StrictMode>,
)
