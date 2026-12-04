import { act, fireEvent, renderHook } from '@testing-library/react'
import { afterEach, beforeEach, expect, it, vi } from 'vitest'

// A browser that vouches for the connection (Chromium's navigator.connection).
const connect = (connection?: object) =>
  connection
    ? Object.defineProperty(navigator, 'connection', { value: connection, configurable: true })
    : Reflect.deleteProperty(navigator, 'connection')

// A fresh copy each test: a visit's count only goes up.
let warm: typeof import('./warmModules')
beforeEach(async () => {
  vi.useFakeTimers()
  vi.resetModules()
  warm = await import('./warmModules')
})
afterEach(() => {
  connect()
  vi.useRealTimers()
})

it('leaves the modules alone on a connection the browser calls metered or slow, or says nothing about', () => {
  const started = renderHook(warm.useWarmModules)
  for (const connection of [
    { effectiveType: '4g', saveData: true },
    { effectiveType: '3g' },
    undefined,
  ]) {
    connect(connection)
    act(() => {
      warm.warmModules(() => true)
      vi.advanceTimersByTime(60000)
    })
    expect(started.result.current).toBe(0)
  }
})

it('starts the Coach at a pause in the input, and the Resume Builder at the next pause once the Coach has started', () => {
  connect({ effectiveType: '4g' })
  const started = renderHook(warm.useWarmModules)
  act(() => {
    warm.warmModules(() => true)
    vi.advanceTimersByTime(1900)
  })
  fireEvent.keyDown(window) // still using Home: the two seconds start over
  act(() => vi.advanceTimersByTime(1900))
  expect(started.result.current).toBe(0)
  act(() => vi.advanceTimersByTime(100))
  expect(started.result.current).toBe(1)
  // The Resume Builder waits for the Coach, however long its download takes.
  act(() => vi.advanceTimersByTime(60000))
  expect(started.result.current).toBe(1)
  act(() => {
    warm.coachSettled()
    vi.advanceTimersByTime(1000)
  })
  fireEvent.pointerDown(window)
  act(() => vi.advanceTimersByTime(1999))
  expect(started.result.current).toBe(1)
  act(() => vi.advanceTimersByTime(1))
  expect(started.result.current).toBe(2)
})

it('starts the Resume Builder too when the Coach was opened, and ready, before any of it', () => {
  connect({ effectiveType: '4g' })
  const started = renderHook(warm.useWarmModules)
  warm.coachSettled()
  act(() => {
    warm.warmModules(() => true)
    vi.advanceTimersByTime(2000)
  })
  expect(started.result.current).toBe(1)
  act(() => vi.advanceTimersByTime(2000))
  expect(started.result.current).toBe(2)
})

it('starts nothing while another page is open, and starts at the first pause once Home is back', () => {
  connect({ effectiveType: '4g' })
  const started = renderHook(warm.useWarmModules)
  let home = false // in a drill, a study session or an interview
  act(() => {
    warm.warmModules(() => home)
    vi.advanceTimersByTime(60000)
  })
  expect(started.result.current).toBe(0)
  home = true
  fireEvent.pointerDown(window) // the tap that opened Home
  act(() => vi.advanceTimersByTime(2000))
  expect(started.result.current).toBe(1)
})
