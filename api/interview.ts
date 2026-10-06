// POST /api/interview: one mock-interview turn (server/interview.ts).
import { aiConfigured } from '../server/claude.js'
import { interviewTurn, type InterviewRequest } from '../server/interview.js'
import { body, json } from './_json.js'

export async function POST(request: Request) {
  if (!aiConfigured()) return json(503, {})
  try {
    return json(200, await interviewTurn(await body<InterviewRequest>(request)))
  } catch (error) {
    console.error('[interview-api]', error)
    return json(502, {})
  }
}
