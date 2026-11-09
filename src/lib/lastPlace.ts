import { navigate } from './router'
import type { Page } from '@/data/nav'
import { PAGE_PATH, pageOf } from './routes'

// Each section remembers the last page open in it (a question, a study session, a filtered list),
// so leaving through the sidebar and coming back picks up where the student was. Clicking the
// section they're already in goes to its top level instead. Kept for the browser tab's session.
// Only the address comes back, not the history entry's state: a page reopened this way doesn't
// have the list it came from behind it, so its back link must go to the list, not Back (which
// would land on whatever page the student was just on).
type Place = { to: string }
const KEY = 'last-place'

function load(): Partial<Record<Page, Place>> {
  try {
    return JSON.parse(sessionStorage.getItem(KEY) ?? '{}')
  } catch {
    return {}
  }
}
let places = load()

export function rememberPlace(path: string, search: string) {
  // Coming back reopens the page, not a drill that was running on it.
  const params = new URLSearchParams(search)
  params.delete('drill')
  const query = params.toString()
  // The Paper LBO is one of Questions' tabs, so it's where Questions was left.
  const at = pageOf(path)
  const page = at === 'paper-lbo' ? 'question-bank' : at
  // An address that isn't any page shows Home, but isn't Home's place: coming back would reopen it.
  const home = PAGE_PATH['report-card']
  if (page === 'report-card' && path !== '/' && path !== home && !path.startsWith(`${home}/`))
    return
  // A page opened from another section (Home's Continue opens a question with from=/home) is a
  // visit, not where this section was left: Questions still opens the student's own list.
  const from = params.get('from')
  if (from && pageOf(from.split('?')[0]) !== page) return
  const place = { to: path + (query ? `?${query}` : '') }
  places = { ...places, [page]: place }
  try {
    sessionStorage.setItem(KEY, JSON.stringify(places))
  } catch {
    // Storage can be blocked; places are still remembered until reload.
  }
}

export function goToPage(page: Page, from: Page, defaultTo = PAGE_PATH[page]) {
  const last = page === from ? undefined : places[page]
  // A remembered library is not unfinished work; an explicit start action may open setup.
  navigate(last?.to === PAGE_PATH[page] ? defaultTo : (last?.to ?? defaultTo))
  window.scrollTo(0, 0)
}

// For tests: start with nothing remembered.
export function forgetPlaces() {
  places = {}
  try {
    sessionStorage.removeItem(KEY)
  } catch {
    // Nothing to clear.
  }
}
