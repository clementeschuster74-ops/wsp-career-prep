import { afterEach, expect, test, vi } from 'vitest'
import { ownerFetch } from './ownerFetch'
afterEach(() => {
  vi.restoreAllMocks()
  vi.unstubAllGlobals()
  localStorage.removeItem('wsp-owner-key')
})
test('owner header is added only to same-origin paid POSTs and existing request headers survive', async () => {
  localStorage.setItem('wsp-owner-key', 'synthetic-owner')
  const fetcher = vi.fn(
    async (_input: RequestInfo | URL, _init?: RequestInit) => new Response('{}'),
  )
  vi.stubGlobal('fetch', fetcher)
  for (const url of [
    '/api/drill',
    '/api/plan/next',
    '/coach-api/coach',
    '/coach-api/live/session',
    '/api/quality-review',
    '/api/voice/transcribe',
  ]) {
    await ownerFetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: '{}',
    })
    const init = fetcher.mock.calls.at(-1)![1] as RequestInit
    expect(new Headers(init.headers).get('X-WSP-Owner')).toBe('synthetic-owner')
    expect(new Headers(init.headers).get('Content-Type')).toBe('application/json')
    expect(init.redirect).toBe('error')
  }
  for (const url of [
    'https://elsewhere.invalid/api/drill',
    '/api/unrelated',
    '/api/voice/status',
  ]) {
    await ownerFetch(url, { method: 'POST' })
    expect(
      new Headers((fetcher.mock.calls.at(-1)![1] as RequestInit)?.headers).has('X-WSP-Owner'),
    ).toBe(false)
  }
})
test('blocked storage retains the original request and never blocks a learner', async () => {
  vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
    throw new Error('blocked')
  })
  const fetcher = vi.fn(
    async (_input: RequestInfo | URL, _init?: RequestInit) => new Response('{}'),
  )
  vi.stubGlobal('fetch', fetcher)
  await expect(ownerFetch('/api/drill', { method: 'POST' })).resolves.toBeInstanceOf(Response)
  expect(new Headers((fetcher.mock.calls[0][1] as RequestInit)?.headers).has('X-WSP-Owner')).toBe(
    false,
  )
})
