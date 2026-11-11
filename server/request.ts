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
  let failure: string | undefined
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
        ...(failure && { failure }),
      }),
    )
  }
  const error = (status: number, message: string, retry = false) => {
    const response = json(status, { error: message, requestId: id })
    if (retry) response.headers.set('Retry-After', '1')
    return response
  }
  let response: Response
  try {
    const configuredLimit = Number(process.env.AI_MAX_INFLIGHT ?? 8)
    const limit = Number.isInteger(configuredLimit) && configuredLimit > 0 ? configuredLimit : 8
    if (aiDisabled() || !configured() || draining) response = error(503, 'ai_unavailable')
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
    failure = failureReason(cause)
    response =
      cause instanceof BodyTooLarge && !admitted
        ? error(413, 'bad_request')
        : error(502, 'ai_unavailable')
  }
  // Nothing here may skip finish(), which frees the in-flight slot.
  try {
    if (!response.ok && !response.headers.has('X-Request-Id')) {
      const value = (await response.clone().json()) as Record<string, unknown>
      response = new Response(JSON.stringify({ ...value, requestId: id }), {
        status: response.status,
        headers: response.headers,
      })
    }
    response.headers.set('X-Request-Id', id)
  } catch {
    // A body that isn't JSON, or headers that can't change: it goes as it is.
  }
  finish(response.status)
  return response
}

// Why an AI call failed, for the request log: the provider's HTTP status, a timeout, or the network
// error's code. Never the request or reply text, which can hold student content.
export function failureReason(cause: unknown): string {
  // AbortSignal.timeout's DOMException isn't an Error in Node, so the timeout is matched by name.
  const name = (cause as { name?: unknown } | null)?.name
  if (name === 'TimeoutError') return 'timeout'
  if (name === 'AbortError') return 'aborted'
  if (!(cause instanceof Error)) return 'unknown'
  const status = (cause as { status?: unknown }).status
  if (typeof status === 'number') return `provider ${status}`
  const code = (cause.cause as { code?: unknown } | undefined)?.code
  if (typeof code === 'string') return `network ${code}`
  if (cause instanceof SyntaxError) return 'invalid reply'
  // The error's kind, never its message: an invalid Authorization header is quoted in it, key too.
  return cause.name.slice(0, 40)
}
