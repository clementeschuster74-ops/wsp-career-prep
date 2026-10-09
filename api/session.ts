// POST /api/session: one study-session turn (server/session.ts).
import { deepseekConfigured } from '../server/deepseek.js'
import { sessionTurn, type SessionRequest } from '../server/session.js'
import { body, json } from './_json.js'

export async function POST(request: Request) {
  if (!deepseekConfigured()) return json(503, {})
  try {
    return json(200, await sessionTurn(await body<SessionRequest>(request)))
  } catch (error) {
    console.error('[session-api]', error)
    return json(502, {})
  }
}
