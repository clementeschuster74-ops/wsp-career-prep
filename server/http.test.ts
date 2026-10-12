import { createServer } from 'node:http'
import { once } from 'node:events'
import { afterEach, expect, test, vi } from 'vitest'
import { handleNode } from './http.ts'

const networkFetch = globalThis.fetch
const servers: ReturnType<typeof createServer>[] = []
afterEach(async () => {
  vi.unstubAllEnvs()
  vi.unstubAllGlobals()
  vi.restoreAllMocks()
  for (const server of servers.splice(0)) {
    server.closeAllConnections()
    await new Promise<void>((resolve) => server.close(() => resolve()))
  }
})
async function listen() {
  const server = createServer((request, response) => {
    const address = server.address()
    if (address && typeof address !== 'string') void handleNode(request, response, address.port)
  })
  servers.push(server)
  server.listen(0, '127.0.0.1')
  await once(server, 'listening')
  const address = server.address()
  if (!address || typeof address === 'string') throw new Error('Listener missing')
  return `http://127.0.0.1:${address.port}`
}
const payload = {
  kind: 'chat',
  question: { q: 'Q', a: 'A', keyPoints: [] },
  points: [],
  history: [],
  text: 'Private',
}
const post = (origin: string, body: string, signal?: AbortSignal) =>
  networkFetch(`${origin}/api/drill`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body,
    signal,
  })

test('the shared transport bounds bodies, checks origin, versions and preserves request IDs', async () => {
  const origin = await listen()
  const fetch = vi.fn()
  vi.stubGlobal('fetch', fetch)
  vi.stubEnv('DEEPSEEK_API_KEY', '')
  for (const [body, status] of [
    ['[', 400],
    ['[]', 400],
    [JSON.stringify({ text: 'x'.repeat(1024 * 1024) }), 413],
    ['{}', 503],
  ] as const) {
    const response = await post(origin, body)
    expect(response.status).toBe(status)
    expect(await response.json()).toMatchObject({ requestId: response.headers.get('x-request-id') })
  }
  const id = '12345678-1234-1234-1234-123456789abc'
  const status = await networkFetch(`${origin}/api/drill/status`, {
    headers: { 'X-Request-Id': id },
  })
  expect(status.headers.get('x-request-id')).toBe(id)
  expect(await status.json()).toEqual({ ai: false })
  expect(
    (
      await networkFetch(`${origin}/api/drill/status`, {
        headers: { Origin: 'https://other.example' },
      })
    ).status,
  ).toBe(403)
  expect(
    (
      await networkFetch(`${origin}/api/drill/status`, {
        headers: { 'Sec-Fetch-Site': 'cross-site' },
      })
    ).status,
  ).toBe(403)
  expect((await networkFetch(`${origin}/api/drill`)).status).toBe(405)
  expect((await networkFetch(`${origin}/version`)).status).toBe(200)
  expect(fetch).not.toHaveBeenCalled()
})

test('socket close propagates to the provider and releases the accepted operation', async () => {
  const origin = await listen()
  vi.stubEnv('DEEPSEEK_API_KEY', 'synthetic')
  vi.stubEnv('AI_MAX_INFLIGHT', '1')
  let providerSignal: AbortSignal | undefined
  const fetch = vi.fn(
    (_url, init) =>
      new Promise<Response>((_resolve, reject) => {
        providerSignal = init.signal
        providerSignal!.addEventListener('abort', () => reject(providerSignal!.reason), {
          once: true,
        })
      }),
  )
  vi.stubGlobal('fetch', fetch)
  const abort = new AbortController()
  const result = post(origin, JSON.stringify(payload), abort.signal).catch(() => null)
  await vi.waitFor(() => expect(providerSignal).toBeDefined())
  abort.abort()
  await result
  await vi.waitFor(() => expect(providerSignal?.aborted).toBe(true))
  fetch.mockResolvedValueOnce(
    Response.json({
      choices: [
        {
          message: {
            content: JSON.stringify({ reply: 'Fine', off_topic: false, wants_retry: false }),
          },
        },
      ],
    }),
  )
  expect((await post(origin, JSON.stringify(payload))).status).toBe(200)
})

test('gateway compact request IDs survive both transport and endpoint logging', async () => {
  const origin = await listen()
  vi.stubEnv('DEEPSEEK_API_KEY', '')
  const id = '12345678123412341234123456789abc'
  const log = vi.spyOn(console, 'info').mockImplementation(() => {})
  const response = await networkFetch(`${origin}/api/drill`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Request-Id': id },
    body: '{}',
  })
  expect(response.headers.get('x-request-id')).toBe(id)
  expect(await response.json()).toMatchObject({ requestId: id })
  expect(JSON.parse(log.mock.calls.at(-1)![0]).id).toBe(id)
})
