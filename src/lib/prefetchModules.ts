import { workspaceOrigin } from './workspace'

// Once the app's first screen is up, the embedded modules' files download in the background, so
// opening Resume Builder, Networking or the AI Coach's chat reads them from the browser's cache
// instead of the network (measured in docs/CURRENT_STATE.md, "Module loading"). Nothing here runs a
// module: each still starts when it is opened.

// What the Resume Builder's page loads before it is ready, relative to /resume-builder/ (its
// Garamond faces come from the Resume engine at /fonts/). prefetchModules.test.ts fails when the
// packaged page (resume-builder/app) loads a file this list lacks.
export const RESUME_FILES = [
  'styles.css',
  'crm.css',
  'docs-workspace.css',
  'embedded.css',
  'assets/fonts/InterVariable.woff2',
  'embedded.mjs',
  'startup.mjs',
  'app.js',
  'wsp-navigation.mjs',
  'wsp-ats-score.mjs',
  'presentation-consistency.mjs',
  'page-editor.mjs',
  'coach-storage.mjs',
  'presentation.mjs',
  'state.mjs',
  'bullet-layout.mjs',
  'bullet-editor.mjs',
  'inline-format.mjs',
  'saved-jobs.mjs',
  'wsp-voice.mjs',
  'crm.mjs',
  'docs-workspace.mjs',
  'coach-renderer.mjs',
  'sync.mjs',
  'design.json',
  'voice.mjs',
  'docs-editor.mjs',
  'document-store.mjs',
  'document-mapping.mjs',
  'crm-state.mjs',
  '../fonts/garamond-regular.ttf',
  '../fonts/garamond-bold.ttf',
  '../fonts/garamond-italic.ttf',
]
// The Coach page's two adapter files (coach/); the page itself is prefetchCoach's.
const COACH_FILES = ['../coach/embedded.js', '../coach/embedded.css']

const COACH_PAGE = '/coach/?view=coach' // CoachWorkspace's frame address, exactly
const DAY = 24 * 60 * 60 * 1000

// Only where the browser itself says the connection is fast and not metered (4G or better, no
// Save-Data). Only Chromium says; elsewhere nothing is fetched ahead, as before.
function allowed() {
  const connection = (
    navigator as Navigator & { connection?: { saveData?: boolean; effectiveType?: string } }
  ).connection
  return connection?.effectiveType === '4g' && !connection.saveData
}

// Each download is done once a day at most, marked only when it finished: after that a visit would
// only revalidate thirty-odd files and parse the Coach's page again. Blocked storage means no
// mark, so nothing is fetched rather than everything on every visit. A mark that isn't a time
// within a day of now (the clock was set back since) counts as none.
function due(mark: string) {
  try {
    return !(Math.abs(Date.now() - Number(localStorage.getItem(mark))) < DAY)
  } catch {
    return false
  }
}
function done(mark: string) {
  try {
    localStorage.setItem(mark, String(Date.now()))
  } catch {
    // due() read it a moment ago; a failed write only means another fetch next visit.
  }
}

// A module being opened needs the connection, so the background download stops for this visit: no
// more files, and the Coach's page is dropped mid-download (measured: the Coach's own frame doesn't
// join a download under way, it starts another beside it).
let yielded = false
let coachFrame: HTMLIFrameElement | null = null
export function yieldPrefetch() {
  yielded = true
  coachFrame?.remove()
}

// The Coach is one 9 MB page. A frame's page has its own cache entry, which fetch() can't fill, so
// a frame fetches it: sandboxed, so none of its scripts run, hidden, and removed once loaded. A
// frame "loads" a refused or error page too, so it counts as done only when the browser's own
// record of the request says 200 (measured: also what a revalidated cached page reports).
function prefetchCoach(origin: string) {
  if (!due('coach-page-prefetched')) return
  const frame = document.createElement('iframe')
  frame.hidden = true
  frame.setAttribute('sandbox', '')
  frame.setAttribute('fetchpriority', 'low')
  frame.addEventListener('load', () => {
    frame.remove()
    const request = performance.getEntriesByName(frame.src).at(-1) as
      PerformanceResourceTiming | undefined
    if (request?.responseStatus === 200) done('coach-page-prefetched')
  })
  frame.src = `${origin}${COACH_PAGE}`
  document.body.append(frame)
  coachFrame = frame
}

export async function prefetchModules() {
  const origin = workspaceOrigin(window.location)
  if (!origin || yielded || !allowed()) return
  prefetchCoach(origin)
  if (!due('module-files-prefetched')) return
  let all = true
  for (const file of [...COACH_FILES, ...RESUME_FILES]) {
    if (yielded) return
    // One at a time and to the end: only a complete response is kept in the cache.
    all =
      (await fetch(`${origin}/resume-builder/${file}`, { priority: 'low' })
        .then(async (response) => (await response.arrayBuffer(), response.ok))
        .catch(() => false)) && all
  }
  if (all) done('module-files-prefetched')
}
