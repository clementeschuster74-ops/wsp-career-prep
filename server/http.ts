import type { IncomingMessage, ServerResponse } from 'node:http'
import { Readable } from 'node:stream'
import { pipeline } from 'node:stream/promises'
import { randomUUID } from 'node:crypto'
import { checkBuild } from '../src/data/builtSchema.js'
import { checkRequest } from '../src/data/planSchema.js'
import { buildTurn } from './build.js'
import { deepseekConfigured } from './deepseek.js'
import { drillTurn } from './drill.js'
import { interviewTurn } from './interview.js'
import { checkNextRequest, nextStepTurn } from './nextStep.js'
import { offersOnlyReal, planConfigured, planTurn } from './plan.js'
import { endpoint, json } from './request.js'
import { sessionTurn } from './session.js'
import { checkDrill, checkInterview, checkSession } from './validation.js'

type Route = (request: Request) => Response | Promise<Response>
const ai =
  <T>(check: (value: unknown) => T | null, turn: (value: T) => Promise<unknown>): Route =>
  (request) =>
    endpoint(request, deepseekConfigured, check, turn)
export const routes = new Map<string, [string, Route]>([
  ['/api/drill', ['POST', ai(checkDrill, drillTurn)]],
  // Whether AI is set up (a DeepSeek key in the environment).
  ['/api/drill/status', ['GET', () => json(200, { ai: deepseekConfigured() })]],
  // A tutor's turn, or building a session for a topic the student typed ({ kind: 'build' }): one
  // path, so every list of the API's paths (the gateway's, the browser's, the Resume bundle's)
  // stays as it is. The gateway weighs a build as the heavier call it is (paid_route).
  [
    '/api/session',
    [
      'POST',
      ai(
        (value) => checkSession(value) ?? checkBuild(value),
        (req) => ('kind' in req ? buildTurn(req) : sessionTurn(req)),
      ),
    ],
  ],
  ['/api/interview', ['POST', ai(checkInterview, interviewTurn)]],
  [
    '/api/plan',
    [
      'POST',
      (request) =>
        endpoint(request, planConfigured, checkRequest, async (req) =>
          (await offersOnlyReal(req)) ? planTurn(req) : json(400, { error: 'bad_request' }),
        ),
    ],
  ],
  ['/api/plan/next', ['POST', ai(checkNextRequest, nextStepTurn)]],
])
const buildSHA = process.env.WSP_BUILD_SHA || ''
export const version = {
  sha: /^[a-f\d]{40}$/i.test(buildSHA) ? buildSHA : 'development',
  builtAt: process.env.WSP_BUILD_TIME || null,
}

// Shared by the packaged listener and Vite; unknown paths remain available to the workspace proxy.
export async function handleNode(request: IncomingMessage, response: ServerResponse, port: number) {
  const supplied = request.headers['x-request-id']
  const id =
    typeof supplied === 'string' && /^(?:[a-f\d]{32}|[a-f\d-]{36})$/i.test(supplied)
      ? supplied
      : randomUUID()
  const start = performance.now()
  const route = routes.get(request.url ?? '')
  const log = (status: number) =>
    console.info(
      JSON.stringify({
        id,
        route: route ? request.url : 'unknown',
        status,
        ms: Math.round(performance.now() - start),
        provider: 'none',
        inputTokens: 0,
        outputTokens: 0,
        cacheTokens: 0,
      }),
    )
  const reply = (status: number, value: Record<string, unknown>) => {
    response.writeHead(status, {
      'Content-Type': 'application/json',
      'Cache-Control': 'no-store',
      'X-Request-Id': id,
    })
    response.end(JSON.stringify(status >= 400 ? { ...value, requestId: id } : value))
    if (request.url?.startsWith('/api/')) log(status)
  }
  const host = request.headers.host
  const allowed = [`127.0.0.1:${port}`, `localhost:${port}`]
  if (
    !host ||
    !allowed.includes(host) ||
    (request.headers.origin && request.headers.origin !== `http://${host}`) ||
    request.headers['sec-fetch-site'] === 'cross-site'
  )
    return reply(403, { error: 'forbidden' })
  if (request.url === '/healthz' && request.method === 'GET')
    return reply(200, { ok: true, service: 'wsp-interview-api' })
  if (request.url === '/version' && request.method === 'GET') return reply(200, version)
  if (!route) return reply(404, { error: 'not_found' })
  if (request.method !== route[0]) return reply(405, { error: 'method_not_allowed' })
  const abort = new AbortController()
  const disconnected = () => {
    if (!response.writableFinished) abort.abort()
  }
  request.once('aborted', disconnected)
  response.once('close', disconnected)
  try {
    let body: string | undefined
    if (request.method === 'POST') {
      if (request.headers['content-type']?.split(';')[0] !== 'application/json')
        return reply(415, { error: 'bad_request' })
      const chunks: Buffer[] = []
      let size = 0
      for await (const chunk of request) {
        size += chunk.length
        if (size > 1024 * 1024) return reply(413, { error: 'bad_request' })
        chunks.push(chunk)
      }
      body = Buffer.concat(chunks).toString('utf8')
      let parsed: unknown
      try {
        parsed = JSON.parse(body)
      } catch {
        return reply(400, { error: 'bad_request' })
      }
      if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed))
        return reply(400, { error: 'bad_request' })
    }
    const headers = new Headers()
    for (const [key, value] of Object.entries(request.headers))
      if (value !== undefined) headers.set(key, Array.isArray(value) ? value.join(', ') : value)
    headers.set('X-Request-Id', id)
    const result = await route[1](
      new Request(`http://${host}${request.url}`, {
        method: request.method,
        headers,
        body,
        signal: abort.signal,
      }),
    )
    response.writeHead(result.status, {
      ...Object.fromEntries(result.headers),
      'x-request-id': id,
      'cache-control': 'no-store',
    })
    if (result.body)
      await pipeline(
        Readable.fromWeb(result.body as import('node:stream/web').ReadableStream),
        response,
      )
    else response.end()
    if (request.method === 'GET') log(result.status)
  } catch {
    if (!response.headersSent && !response.destroyed) reply(502, { error: 'ai_unavailable' })
    else response.destroy()
  } finally {
    request.removeListener('aborted', disconnected)
    response.removeListener('close', disconnected)
  }
}
