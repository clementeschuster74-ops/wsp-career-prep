import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import { keepFocusOut, moduleReady } from './workspace'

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

it('waits for a module to say it is showing, and no longer than the limit', async () => {
  const said = (type: string, origin = window.location.origin) =>
    window.dispatchEvent(new MessageEvent('message', { data: { type }, origin }))
  for (const type of ['wsp-coach-ready', 'wsp-resume-view']) {
    let settled = false
    void moduleReady().then(() => (settled = true))
    said('wsp-resume-ready') // ready, but Networking is still to be drawn
    said(type, 'https://elsewhere.example')
    await vi.advanceTimersByTimeAsync(29000)
    expect(settled).toBe(false)
    said(type)
    await vi.advanceTimersByTimeAsync(0)
    expect(settled).toBe(true)
  }
  let settled = false
  void moduleReady(5000).then(() => (settled = true)) // a module that never starts holds nothing for good
  await vi.advanceTimersByTimeAsync(5000)
  expect(settled).toBe(true)
})
