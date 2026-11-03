import { AsyncLocalStorage } from 'node:async_hooks'
import { randomUUID } from 'node:crypto'

export type Usage = {
  provider: string
  inputTokens: number
  outputTokens: number
  cacheTokens: number
}
export const requestContext = new AsyncLocalStorage<{ signal: AbortSignal; usage: Usage }>()
// The same values as the gateway and runtime/resume/provider_guard.py.
export const aiDisabled = () => /^\s*(1|true|yes)\s*$/i.test(process.env.AI_DISABLED ?? '')
let active = 0
let draining = false
export const drain = () => {
  draining = true
}
export const requestId = (request: Request) => {
  const supplied = request.headers.get('x-request-id') ?? ''
  return /^(?:[a-f0-9]{32}|[a-f0-9-]{36})$/i.test(supplied) ? supplied : randomUUID()
}
export const json = (status: number, value: unknown) =>
  new Response(JSON.stringify(value), {
    status,
    headers: { 'Content-Type': 'application/json' },
  })

// A sliding window of request times per client, keyed by x-forwarded-for. The packaged gateway
// (resume-builder/server.py) limits per IP itself and does not forward that header, so this cap is
// for the dev server and direct callers, and a request without the header is not counted (one shared
// bucket would throttle every student together). The map is capped so a spoofed header cannot grow it.
const hits = new Map<string, number[]>()
const WINDOW_MS = 60_000
const MAX_CLIENTS = 5000
// Seconds until this client may retry, or 0 when the request is within its limit.
export function rateWait(request: Request, now = Date.now()) {
  const configured = Number(process.env.AI_RATE_PER_MIN ?? 60)
  const max = Number.isInteger(configured) && configured > 0 ? configured : 60
  const key = request.headers.get('x-forwarded-for')?.split(',')[0].trim().slice(0, 64)
  if (!key) return 0
  if (hits.size > 100)
    for (const [other, times] of hits)
      if (times[times.length - 1] <= now - WINDOW_MS) hits.delete(other)
  const recent = (hits.get(key) ?? []).filter((t) => t > now - WINDOW_MS)
  hits.delete(key)
  if (hits.size >= MAX_CLIENTS) hits.delete(hits.keys().next().value!)
  if (recent.length >= max) {
    hits.set(key, recent)
    return Math.ceil((recent[0] + WINDOW_MS - now) / 1000)
  }
  hits.set(key, [...recent, now])
  return 0
}

export class BodyTooLarge extends Error {}
export async function readBounded(body: ReadableStream<Uint8Array> | null, limit: number) {
  if (!body) return ''
  const reader = body.getReader()
  const chunks: Uint8Array[] = []
  let size = 0
  try {
    while (true) {
      const { done, value } = await reader.read()
      if (done) break
      size += value.byteLength
      if (size > limit) throw new BodyTooLarge('Body too large.')
      chunks.push(value)
    }
    return Buffer.concat(chunks).toString('utf8')
  } catch (error) {
    await reader.cancel().catch(() => {})
    throw error
  } finally {
    reader.releaseLock()
  }
}

export async function endpoint<T>(
  request: Request,
  configured: () => boolean,
  check: (value: unknown) => T | null,
  run: (value: T) => Promise<unknown>,
) {
  const id = requestId(request)
  const start = performance.now()
  const usage = { provider: 'none', inputTokens: 0, outputTokens: 0, cacheTokens: 0 }
  let admitted = false
  let finished = false
  const finish = (status: number) => {
    if (finished) return
    finished = true
    if (admitted) active--
    console.info(
      JSON.stringify({
        id,
        route: new URL(request.url).pathname,
        status,
        ms: Math.round(performance.now() - start),
        ...usage,
      }),
    )
  }
  const error = (status: number, message: string, retry: boolean | number = false) => {
    const response = json(status, { error: message, requestId: id })
    if (retry) response.headers.set('Retry-After', String(retry === true ? 1 : retry))
    return response
  }
  let response: Response
  let wait = 0
  try {
    const configuredLimit = Number(process.env.AI_MAX_INFLIGHT ?? 8)
    const limit = Number.isInteger(configuredLimit) && configuredLimit > 0 ? configuredLimit : 8
    if (aiDisabled() || !configured() || draining) response = error(503, 'ai_unavailable')
    else if ((wait = rateWait(request))) response = error(429, 'rate_limited', wait)
    else if (active >= limit) response = error(503, 'ai_unavailable', true)
    else {
      const raw = await readBounded(request.body, 1024 * 1024)
      if (Buffer.byteLength(raw) > 1024 * 1024) response = error(413, 'bad_request')
      else {
        let value: T | null = null
        try {
          value = check(JSON.parse(raw))
        } catch {
          /* Invalid JSON or shape. */
        }
        if (value === null) response = error(400, 'bad_request')
        else {
          // Admission is synchronous after parsing: concurrent requests cannot claim the last slot.
          if (active >= limit) response = error(503, 'ai_unavailable', true)
          else {
            request.signal.throwIfAborted()
            active++
            admitted = true
            const result = await requestContext.run({ signal: request.signal, usage }, () =>
              run(value),
            )
            response = result instanceof Response ? result : json(200, result)
          }
        }
      }
    }
  } catch (cause) {
    response =
      cause instanceof BodyTooLarge && !admitted
        ? error(413, 'bad_request')
        : error(502, 'ai_unavailable')
  }
  if (!response.ok && !response.headers.has('X-Request-Id')) {
    const value = (await response.json()) as Record<string, unknown>
    response = new Response(JSON.stringify({ ...value, requestId: id }), {
      status: response.status,
      headers: response.headers,
    })
  }
  response.headers.set('X-Request-Id', id)
  finish(response.status)
  return response
}
