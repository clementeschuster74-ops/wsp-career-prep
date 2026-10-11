// POST /api/plan/next: Progress's recommended next step, picked by Claude (server/nextStep.ts).
import { aiConfigured } from '../../server/claude.js'
import { checkNextRequest, nextStepTurn } from '../../server/nextStep.js'
import { json } from '../_json.js'

export async function POST(request: Request) {
  if (!aiConfigured()) return json(503, { error: 'No ANTHROPIC_API_KEY set.' })
  const req = checkNextRequest(await request.json().catch(() => null))
  if (!req) return json(400, { error: 'Invalid next-step request.' })
  try {
    return json(200, await nextStepTurn(req))
  } catch (error) {
    console.error('[next-step-api]', error)
    return json(502, { error: 'The AI did not pick a step.' })
  }
}
