import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import { keepFocusOut } from './workspace'

beforeEach(() => vi.useFakeTimers())
afterEach(() => {
  vi.useRealTimers()
  document.body.replaceChildren()
})

it('gives focus taken by an unopened module back to the control in use, or to the page if it was left', () => {
  const field = document.body.appendChild(document.createElement('input'))
  const frame = document.body.appendChild(document.createElement('iframe'))
  frame.tabIndex = 0
  field.focus()
  const undo = keepFocusOut(() => frame)
  // The module focuses something of its own as it starts: the window loses focus to its frame.
  const taken = () => {
    frame.focus()
    window.dispatchEvent(new Event('blur'))
    vi.runAllTimers()
  }
  taken()
  expect(document.activeElement).toBe(field)
  field.blur() // a tap on the page: the field is no longer in use
  vi.runAllTimers()
  taken()
  expect(document.activeElement).toBe(document.body)
  undo()
  taken()
  expect(document.activeElement).toBe(frame)
})
