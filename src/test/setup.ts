import '@testing-library/jest-dom/vitest'
import { forgetPlaces } from '@/lib/lastPlace'
import { setDepth, setRole } from '@/lib/role'
import { setLearner } from '@/lib/learner'
import { ROLES } from '@/data/curriculum'
globalThis.ResizeObserver ??= class {
  observe() {}
  unobserve() {}
  disconnect() {}
}
window.scrollTo = () => {}
Element.prototype.scrollIntoView = () => {}
// jsdom has no top layer. Real modality/focus is exercised by check-modal-focus.mjs.
HTMLDialogElement.prototype.showModal ??= function () {
  this.open = true
}
HTMLDialogElement.prototype.show ??= function () {
  this.open = true
}
HTMLDialogElement.prototype.close ??= function () {
  this.open = false
}
// The URL drives what's on screen, so each test starts from the home page, with no saved
// preferences from earlier tests.
beforeEach(() => {
  window.history.replaceState(null, '', '/')
  localStorage.clear()
  sessionStorage.clear()
  forgetPlaces()
  setRole(ROLES[0])
  setDepth('focused')
  setLearner({ name: '', declined: false })
  // No AI server in tests (tests that need one stub it): fail fast so drills use their rules.
  vi.stubGlobal('fetch', async () => ({ ok: false }))
})
