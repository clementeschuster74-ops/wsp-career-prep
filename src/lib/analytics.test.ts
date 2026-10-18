// The tracker is off in tests; these load a fresh copy as if in the browser.
async function tracker() {
  vi.resetModules()
  vi.stubEnv('MODE', 'production')
  return import('./analytics')
}

beforeEach(() => {
  vi.useFakeTimers()
  Object.defineProperty(document, 'visibilityState', { value: 'visible', configurable: true })
})
afterEach(() => {
  vi.useRealTimers()
  vi.unstubAllEnvs()
  vi.unstubAllGlobals()
  localStorage.clear()
})

test('active time on a question goes out in one batch, idle time and own questions do not', async () => {
  const fetch = vi.fn(async () => new Response(null, { status: 202 }))
  vi.stubGlobal('fetch', fetch)
  const { startView } = await tracker()
  startView('question-bank', 'ACC-3')
  window.dispatchEvent(new Event('keydown'))
  // Counted until two minutes after the last input; the third minute is idle.
  vi.advanceTimersByTime(180_000)
  startView('question-bank', 'MY-1')
  vi.advanceTimersByTime(15_000)
  expect(fetch).toHaveBeenCalledTimes(1)
  const [url, init] = fetch.mock.calls[0] as unknown as [string, RequestInit]
  expect(url).toBe('/api/events')
  const body = JSON.parse(init.body as string)
  expect(body.events).toEqual([
    expect.objectContaining({ name: 'view', page: 'question-bank', target: 'ACC-3', value: 120 }),
  ])
  expect(body.visitor).toMatch(/^[0-9a-f-]{36}$/)
  expect(JSON.stringify(body)).not.toContain('MY-1')
})

test("the owner's own browser sends nothing", async () => {
  localStorage.setItem('wsp-owner-key', 'synthetic-owner')
  const fetch = vi.fn()
  vi.stubGlobal('fetch', fetch)
  const { startView, track } = await tracker()
  startView('report-card')
  track({ name: 'ai', detail: 'study' })
  vi.advanceTimersByTime(30_000)
  expect(fetch).not.toHaveBeenCalled()
})
