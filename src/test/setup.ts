import '@testing-library/jest-dom/vitest'
import { forgetPlaces } from '@/lib/lastPlace'
import { setRole } from '@/lib/role'
import { ROLES } from '@/data/curriculum'
globalThis.ResizeObserver ??= class {
  observe() {}
  unobserve() {}
  disconnect() {}
}
window.scrollTo = () => {}
Element.prototype.scrollIntoView = () => {}
// The URL drives what's on screen, so each test starts from the home page, with no saved
// preferences from earlier tests.
beforeEach(() => {
  window.history.replaceState(null, '', '/')
  localStorage.clear()
  sessionStorage.clear()
  forgetPlaces()
  setRole(ROLES[0])
  // No AI server in tests (tests that need one stub it): fail fast so drills use their rules.
  vi.stubGlobal('fetch', async () => ({ ok: false }))
})
