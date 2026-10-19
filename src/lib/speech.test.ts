import { act, renderHook } from '@testing-library/react'
import { useVoice } from './speech'
afterEach(() => {
  vi.useRealTimers()
  vi.unstubAllGlobals()
})

test('a failed availability lookup is retried on the next line', async () => {
  const fetcher = vi.fn(async (url: string) =>
    url.endsWith('/status') ? { ok: false } : { ok: false },
  )
  vi.stubGlobal('fetch', fetcher)
  const voice = renderHook(() => useVoice())
  await act(async () => {
    voice.result.current.say('First')
  })
  await act(async () => {
    voice.result.current.say('Second')
  })
  expect(fetcher.mock.calls.filter(([url]) => url.endsWith('/status'))).toHaveLength(2)
  voice.unmount()
})

test('a hanging status lookup has a deadline and leaves the fallback usable', async () => {
  vi.useFakeTimers()
  const ended = vi.fn()
  vi.stubGlobal(
    'fetch',
    (_: string, init: RequestInit) =>
      new Promise((_, reject) =>
        init.signal?.addEventListener('abort', () =>
          reject(new DOMException('Aborted', 'AbortError')),
        ),
      ),
  )
  const voice = renderHook(() => useVoice())
  act(() => voice.result.current.say('Synthetic', ended))
  await act(async () => vi.advanceTimersByTimeAsync(5000))
  expect(ended).toHaveBeenCalledTimes(1)
  expect(voice.result.current.speaking).toBe(false)
  voice.unmount()
})

test('a paid speech timeout falls back and invalidates the cached availability', async () => {
  vi.useFakeTimers()
  const ended = vi.fn()
  const fetcher = vi.fn((url: string, init: RequestInit) =>
    url.endsWith('/status')
      ? Promise.resolve({ ok: true, json: async () => ({ voice: true }) })
      : new Promise((_, reject) =>
          init.signal?.addEventListener('abort', () =>
            reject(new DOMException('Aborted', 'AbortError')),
          ),
        ),
  )
  vi.stubGlobal('fetch', fetcher)
  const voice = renderHook(() => useVoice())
  act(() => voice.result.current.say('Synthetic', ended))
  await act(async () => vi.advanceTimersByTimeAsync(25_000))
  expect(ended).toHaveBeenCalledTimes(1)
  expect(voice.result.current.speaking).toBe(false)
  act(() => voice.result.current.say('Next line'))
  await act(async () => vi.advanceTimersByTimeAsync(0))
  expect(fetcher.mock.calls.filter(([url]) => url.endsWith('/status'))).toHaveLength(2)
  voice.unmount()
})

test('voice off is asked once, so no spoken line waits on asking again', async () => {
  const fetcher = vi.fn(async () => ({ ok: true, json: async () => ({ voice: false }) }))
  vi.stubGlobal('fetch', fetcher)
  vi.resetModules() // a tab that hasn't asked yet
  const fresh = (await import('./speech')).useVoice
  const voice = renderHook(() => fresh())
  await act(async () => voice.result.current.say('First'))
  await act(async () => voice.result.current.say('Second'))
  expect(fetcher).toHaveBeenCalledTimes(1)
  voice.unmount()
})
