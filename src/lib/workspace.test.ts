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

it('waits for a module to say it is showing or failed, and no longer than the limit', async () => {
  const said = (type: string, origin = window.location.origin) =>
    window.dispatchEvent(new MessageEvent('message', { data: { type }, origin }))
  const waiting = async (limit?: number) => {
    const state = { settled: false }
    vi.resetModules() // a new visit: what a module said in the last one is forgotten
    const { moduleReady } = await import('./workspace')
    return { state, wait: () => void moduleReady(limit).then(() => (state.settled = true)) }
  }
  for (const type of ['wsp-coach-ready', 'wsp-resume-view', 'wsp-resume-failed']) {
    const { state, wait } = await waiting()
    wait()
    said('wsp-resume-ready') // ready, but Networking is still to be drawn
    said(type, 'https://elsewhere.example')
    await vi.advanceTimersByTimeAsync(29000)
    expect(state.settled).toBe(false)
    said(type)
    await vi.advanceTimersByTimeAsync(0)
    expect(state.settled).toBe(true)
  }
  const early = await waiting()
  said('wsp-coach-ready') // said before anyone asked
  early.wait()
  await vi.advanceTimersByTimeAsync(0)
  expect(early.state.settled).toBe(true)
  const never = await waiting(5000) // a module that never starts holds nothing for good
  never.wait()
  await vi.advanceTimersByTimeAsync(4999)
  expect(never.state.settled).toBe(false)
  await vi.advanceTimersByTimeAsync(1)
  expect(never.state.settled).toBe(true)
  const standalone = await waiting() // the app as a file: no workspace, no module to wait for
  vi.stubGlobal('location', { protocol: 'file:', origin: 'null' })
  standalone.wait()
  await vi.advanceTimersByTimeAsync(0)
  vi.unstubAllGlobals()
  expect(standalone.state.settled).toBe(true)
})
