import { act, fireEvent, renderHook } from '@testing-library/react'
import { afterEach, beforeEach, expect, it, vi } from 'vitest'

const saveData = (on: boolean) =>
  on
    ? Object.defineProperty(navigator, 'connection', {
        value: { saveData: true },
        configurable: true,
      })
    : Reflect.deleteProperty(navigator, 'connection')
// The Coach's page as the network hands it over: all at once, or all of a small one after `wait` ms.
const coachPage = (wait = 0) =>
  vi.stubGlobal(
    'fetch',
    vi.fn(async () =>
      wait
        ? {
            ok: true,
            headers: new Headers(),
            body: new ReadableStream({
              start: (stream) =>
                void setTimeout(() => {
                  stream.enqueue(new Uint8Array(1000))
                  stream.close()
                }, wait),
            }),
          }
        : new Response('page'),
    ),
  )
// Lets the download's reads run, then `ms` pass.
const pass = (ms: number) => act(() => vi.advanceTimersByTimeAsync(ms))

// A fresh copy each test: a visit's count only goes up.
let warm: typeof import('./warmModules')
beforeEach(async () => {
  vi.useFakeTimers()
  vi.resetModules()
  coachPage()
  warm = await import('./warmModules')
})
afterEach(() => {
  saveData(false)
  vi.unstubAllGlobals()
  vi.useRealTimers()
})

it('leaves the modules alone where the student saves data, offline, where the workspace is down, and where the Coach arrives too slowly', async () => {
  const started = renderHook(warm.useWarmModules)
  saveData(true)
  warm.warmModules(() => true)
  await pass(60000)
  expect(fetch).not.toHaveBeenCalled()
  saveData(false)

  vi.stubGlobal('fetch', vi.fn().mockRejectedValue(new TypeError('offline')))
  warm.warmModules(() => true)
  await pass(60000)
  expect(fetch).toHaveBeenCalledWith(expect.stringMatching(/\/coach\/\?view=coach$/))
  expect(started.result.current).toBe(0)

  vi.resetModules()
  warm = await import('./warmModules')
  const down = renderHook(warm.useWarmModules)
  vi.stubGlobal('fetch', vi.fn().mockResolvedValue(new Response('Bad gateway', { status: 502 })))
  warm.warmModules(() => true)
  await pass(60000)
  expect(fetch).toHaveBeenCalled()
  expect(down.result.current).toBe(0)

  vi.resetModules()
  warm = await import('./warmModules')
  const slow = renderHook(warm.useWarmModules)
  coachPage(4001)
  warm.warmModules(() => true)
  await pass(60000)
  expect(fetch).toHaveBeenCalled()
  expect(slow.result.current).toBe(0)
})

it('downloads the Coach at a pause in the input, starts it at the next, and the Resume Builder at a pause once the Coach has started', async () => {
  const started = renderHook(warm.useWarmModules)
  // The page names its script, most of the download: a megabyte at once, then two slow pieces,
  // then the end.
  let piece = 0
  vi.stubGlobal(
    'fetch',
    vi.fn(async (url: string) =>
      url.endsWith('.js')
        ? {
            ok: true,
            headers: new Headers(),
            body: new ReadableStream({
              pull: (stream) =>
                new Promise<void>((sent) =>
                  setTimeout(
                    () => sent(++piece > 3 ? stream.close() : stream.enqueue(new Uint8Array(1e6))),
                    piece ? 9000 : 100,
                  ),
                ),
            }),
          }
        : new Response('page', {
            headers: {
              Link: '</coach/files/0123456789abcdef.js>; rel=modulepreload, </coach/embedded.css>; rel=preload; as=style',
            },
          }),
    ),
  )
  warm.warmModules(() => true)
  await pass(9900) // nobody has touched Home yet: ten seconds, not two
  expect(fetch).not.toHaveBeenCalled()
  fireEvent.keyDown(window) // using Home: two seconds from here
  await pass(1900)
  fireEvent.keyDown(window) // still using it: the two seconds start over
  await pass(1900)
  expect(fetch).not.toHaveBeenCalled()
  await pass(100)
  expect(vi.mocked(fetch).mock.calls).toEqual([
    [expect.stringMatching(/\/coach\/\?view=coach$/)],
    [expect.stringMatching(/^http.*\/coach\/files\/0123456789abcdef\.js$/)],
  ])
  // However slowly its later pieces come, and whatever the student does meanwhile.
  await pass(27000)
  fireEvent.keyDown(window)
  await pass(100 + 1999)
  expect(started.result.current).toBe(0)
  await pass(1)
  expect(started.result.current).toBe(1)
  // The Resume Builder waits for the Coach, however long its start takes.
  await pass(60000)
  expect(started.result.current).toBe(1)
  warm.coachSettled()
  await pass(1000)
  fireEvent.pointerDown(window)
  await pass(1999)
  expect(started.result.current).toBe(1)
  await pass(1)
  expect(started.result.current).toBe(2)
})

it('starts the Resume Builder too when the Coach was opened, and ready, before any of it', async () => {
  const started = renderHook(warm.useWarmModules)
  warm.coachSettled()
  warm.warmModules(() => true)
  await pass(9999)
  expect(fetch).not.toHaveBeenCalled()
  await pass(1) // an untouched Home: the first step after ten seconds, the others two apart
  expect(fetch).toHaveBeenCalled()
  await pass(2000)
  expect(started.result.current).toBe(1)
  await pass(2000)
  expect(started.result.current).toBe(2)
})

it('counts an input from before its steps were armed: two seconds, not ten', async () => {
  fireEvent.touchMove(window) // Home scrolled while the app's other pages were still loading
  await pass(5000)
  warm.warmModules(() => true)
  await pass(1999)
  expect(fetch).not.toHaveBeenCalled()
  await pass(1)
  expect(fetch).toHaveBeenCalled()
})

it('does nothing while another page is open, and begins at the first pause once Home is back', async () => {
  const started = renderHook(warm.useWarmModules)
  let home = false // in a drill, a study session or an interview
  warm.warmModules(() => home)
  await pass(60000)
  expect(fetch).not.toHaveBeenCalled()
  home = true
  fireEvent.pointerDown(window) // the tap that opened Home
  await pass(2000)
  expect(fetch).toHaveBeenCalled()
  home = false // left again: the page is in, and its start waits for Home
  await pass(60000)
  expect(started.result.current).toBe(0)
  home = true
  fireEvent.pointerDown(window)
  await pass(2000)
  expect(started.result.current).toBe(1)
})
