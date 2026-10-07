import { navigate } from './router'
import { isAIMode, type Page } from '@/data/nav'
import { PAGE_PATH, pageOf } from './routes'

// Each section remembers the last page open in it (a question, a study session, a filtered list),
// so leaving through the sidebar and coming back picks up where the student was. Clicking the
// section they're already in goes to its top level instead. Kept for the browser tab's session.
// Only the address comes back, not the history entry's state: a page reopened this way doesn't
// have the list it came from behind it, so its back link must go to the list, not Back (which
// would land on whatever page the student was just on).
type Place = { to: string }
const KEY = 'last-place'

function load(): Partial<Record<Page | 'interview-coach' | 'ai-coach', Place>> {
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
  const page = pageOf(path)
  const place = { to: path + (query ? `?${query}` : '') }
  places = {
    ...places,
    [page]: place,
    ...(isAIMode(page) ? { 'ai-coach': place } : {}),
    ...(page === 'coach' || page === 'mock-interviews' ? { 'interview-coach': place } : {}),
  }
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

// One sidebar destination, while each mode still remembers its own unfinished work.
export function goToAIWorkspace(from: Page) {
  const last = places['ai-coach'] ?? places['interview-coach'] ?? places.coaching
  navigate(isAIMode(from) ? PAGE_PATH.coaching : (last?.to ?? PAGE_PATH.coaching))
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
