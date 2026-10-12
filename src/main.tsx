import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import './index.css'
import App from './App.tsx'
import { Welcome } from '@/components/Welcome'

// A tab left open across a deploy can ask for a page file the new build replaced, and that error
// unmounts the app. Reload once per build to get the current files; nothing is stored otherwise.
// Only a build fires vite:preloadError, so development keeps React's default handler.
let chunkFailed = false
window.addEventListener('vite:preloadError', () => (chunkFailed = true))
const onUncaughtError = (error: unknown) => {
  reportError(error) // React's production default.
  if (!chunkFailed) return
  try {
    if (sessionStorage.getItem('chunk-reload') === import.meta.url) return
    sessionStorage.setItem('chunk-reload', import.meta.url)
  } catch {
    return // Storage blocked: nothing would stop a reload loop, so don't reload.
  }
  location.reload()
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
