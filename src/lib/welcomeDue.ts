import { currentUrl } from './currentUrl'
import { movedHome, PAGE_PATH } from './routes'

// Whether the log-in shows before the app: once per tab, when it opens on Home (a deep link, a
// Home link with a query, or a reload mid-task goes straight in). Apart from the log-in itself so
// the first file to run (boot.ts) can ask it before React is here.
export const SEEN = 'welcomed'
export function welcomeDue() {
  try {
    if (sessionStorage.getItem(SEEN)) return false
  } catch {
    // Storage can be blocked; then it shows on each landing.
  }
  // On a landing: the root or Home, at its address or an old one (/progress)
  const url = currentUrl()
  const path = movedHome(url.pathname) ?? url.pathname
  return ['/', PAGE_PATH['report-card']].includes(path) && !url.search
}
