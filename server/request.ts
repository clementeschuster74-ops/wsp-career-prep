import { AsyncLocalStorage } from 'node:async_hooks'
import { randomUUID } from 'node:crypto'

export type Usage = {
  provider: string
  inputTokens: number
  outputTokens: number
  cacheTokens: number
}
// `say` is there when the caller shows the reply as it is written: it takes each new piece of what
// the interviewer or tutor says, or null when a rejected reply is being written again from the start.
export const requestContext = new AsyncLocalStorage<{
  signal: AbortSignal
  usage: Usage
  say?: (text: string | null) => void
}>()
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
  // Milliseconds until the first words of a streamed reply left for the browser.
  let firstWords: number | undefined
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
        ...(firstWords !== undefined && { firstWords }),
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
  // A streamed reply is finished, and its in-flight slot freed, when its last line is written.
  let streaming = false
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
            // A browser that asks for it (Accept: application/x-ndjson) gets the reply's words as
            // they are written, one JSON object a line: {"text"} for each new piece, {"restart"}
            // when a rejected reply starts over, then {"done": the checked reply} or {"error"}.
            // Until the first words exist nothing is sent, so a turn that fails or finishes before
            // them is the same plain JSON reply, with the same status, as an unstreamed one.
            const lines: string[] = []
            let out: ReadableStreamDefaultController<Uint8Array> | undefined
            const encoder = new TextEncoder()
            const line = (item: unknown) => {
              const text = JSON.stringify(item) + '\n'
              try {
                if (out) out.enqueue(encoder.encode(text))
                else lines.push(text)
              } catch {
                // The browser left; the turn's signal has already cancelled the work.
              }
            }
            let spoke!: () => void
            const speaking = new Promise<'speaking'>(
              (resolve) => (spoke = () => resolve('speaking')),
            )
            const say = /\bapplication\/x-ndjson\b/.test(request.headers.get('accept') ?? '')
              ? (text: string | null) => {
                  if (text === null)
                    return void (firstWords !== undefined && line({ restart: true }))
                  firstWords ??= Math.round(performance.now() - start)
                  line({ text })
                  spoke()
                }
              : undefined
            const turn = requestContext.run({ signal: request.signal, usage, say }, () =>
              run(value),
            )
            if ((await Promise.race([speaking, turn.then(() => 'done' as const)])) === 'done') {
              const result = await turn
              response = result instanceof Response ? result : json(200, result)
            } else {
              streaming = true
              response = new Response(
                new ReadableStream<Uint8Array>({
                  start(controller) {
                    out = controller
                    for (const text of lines) controller.enqueue(encoder.encode(text))
                  },
                }),
                { headers: { 'Content-Type': 'application/x-ndjson' } },
              )
              void turn
                .then(
                  (result) => {
                    line({ done: result })
                    finish(200)
                  },
                  (cause) => {
                    failure = failureReason(cause)
                    line({ error: 'ai_unavailable', requestId: id })
                    finish(502)
                  },
                )
                .then(() => {
                  try {
                    out?.close()
                  } catch {
                    // Already closed by the browser leaving.
                  }
                })
            }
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
  if (!streaming) finish(response.status)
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
