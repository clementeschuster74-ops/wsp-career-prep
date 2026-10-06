// POST /api/session: one study-session turn (server/session.ts).
import { aiConfigured } from '../server/claude.js'
import { sessionTurn, type SessionRequest } from '../server/session.js'
import { body, json } from './_json.js'

export async function POST(request: Request) {
  if (!aiConfigured()) return json(503, {})
  try {
    return json(200, await sessionTurn(await body<SessionRequest>(request)))
  } catch (error) {
    console.error('[session-api]', error)
    return json(502, {})
  }
}
