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
  localStorage.setItem('wsp-owner', '1') // Set on signing in to the command center.
  const fetch = vi.fn()
  vi.stubGlobal('fetch', fetch)
  const { startView, track } = await tracker()
  startView('report-card')
  track({ name: 'ai', detail: 'study' })
  vi.advanceTimersByTime(30_000)
  expect(fetch).not.toHaveBeenCalled()
})

test("the student's name and role ride along, and the owner's change comes back once", async () => {
  localStorage.setItem('learner', JSON.stringify({ name: 'Ada Lovelace', declined: false }))
  localStorage.setItem('role', 'Private Equity')
  const change = { name: 'Ada L.', role: 'Sales & Trading', at: '2026-10-17T12:00:00.000Z' }
  const fetch = vi.fn(async () =>
    Response.json({ status: 'accepted', account: change }, { status: 202 }),
  )
  vi.stubGlobal('fetch', fetch)
  const { track, flush } = await tracker()
  const { currentLearner } = await import('./learner')
  const { currentRole } = await import('./role')
  track({ name: 'ai', detail: 'study' })
  flush()
  const first = JSON.parse(
    (fetch.mock.calls[0] as unknown as [string, RequestInit])[1].body as string,
  )
  expect([first.name, first.role, first.account]).toEqual([
    'Ada Lovelace',
    'Private Equity',
    undefined,
  ])
  await vi.waitFor(() => expect(currentLearner().name).toBe('Ada L.'))
  expect(currentRole()).toBe('Sales & Trading')
  // The next batch says it has this change, so the server stops sending it.
  track({ name: 'ai', detail: 'study' })
  flush()
  const next = JSON.parse(
    (fetch.mock.calls[1] as unknown as [string, RequestInit])[1].body as string,
  )
  expect([next.name, next.account]).toEqual(['Ada L.', change.at])
})

test('a refusal rests sending for 10 minutes', async () => {
  const fetch = vi.fn(async () => new Response(null, { status: 503 }))
  vi.stubGlobal('fetch', fetch)
  const { track, flush } = await tracker()
  track({ name: 'ai', detail: 'study' })
  flush()
  await vi.waitFor(() => expect(fetch).toHaveBeenCalledTimes(1))
  await Promise.resolve()
  track({ name: 'ai', detail: 'study' })
  flush()
  expect(fetch).toHaveBeenCalledTimes(1)
  vi.advanceTimersByTime(600_001)
  track({ name: 'ai', detail: 'study' })
  flush()
  expect(fetch).toHaveBeenCalledTimes(2)
})

test('tracking still works over plain http, where crypto.randomUUID is missing', async () => {
  const fetch = vi.fn(async () => new Response(null, { status: 202 }))
  vi.stubGlobal('fetch', fetch)
  vi.stubGlobal('crypto', { getRandomValues: crypto.getRandomValues.bind(crypto) })
  const { track, flush } = await tracker()
  expect(() => track({ name: 'ai', detail: 'study' })).not.toThrow()
  flush()
  const body = JSON.parse(
    (fetch.mock.calls[0] as unknown as [string, RequestInit])[1].body as string,
  )
  expect(body.visitor).toMatch(
    /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/,
  )
  expect(body.events[0].id).toBeTruthy()
})
