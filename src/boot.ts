import './index.css'
import { landing } from './lib/landing'
import { followNewBuild } from './lib/offline'
import { reloadOnce } from './lib/reloadOnce'
import { welcomeDue } from './lib/welcomeDue'

// The first file to run, and small: it waits for nothing but itself. A visit that goes straight in
// (a reload, a deep link, a tab left open across a new build) asks for the app's frame and the page
// it lands on now, alongside React and the log-in's file, in one round of requests; they used to
// wait until React had arrived. A visit that opens on the log-in gets the log-in's files alone
// first, and main.tsx asks for the rest behind it. The styles are imported here so the page
// links them itself, and vite.config.ts has it preload the log-in's file and React the same way.
followNewBuild()
if (!welcomeDue()) {
  void landing()
  // A failed request is asked for again, and reported, when the app renders (lib/lazyPage).
  void import('./App.tsx').catch(() => {})
}
// Without the log-in's file there is no app to report the failure: get the current files once
// (a new build may have replaced it), else say so in place of a blank page.
void import('./main.tsx').catch((error: unknown) => {
  if (reloadOnce()) return
  document.getElementById('root')!.textContent =
    'Wall Street Prep could not load. Check your connection, then reload the page.'
  throw error
})
