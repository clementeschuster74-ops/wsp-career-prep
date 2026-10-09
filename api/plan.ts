// POST /api/plan: a study plan from DeepSeek (server/plan.ts), checked before it's returned.
import { checkRequest } from '../src/data/planSchema.js'
import { offersOnlyReal, planConfigured, planTurn } from '../server/plan.js'
import { json } from './_json.js'

export async function POST(request: Request) {
  if (!planConfigured()) return json(503, { error: 'No DEEPSEEK_API_KEY set.' })
  const req = checkRequest(await request.json().catch(() => null))
  if (!req || !(await offersOnlyReal(req))) return json(400, { error: 'Invalid plan request.' })
  try {
    return json(200, await planTurn(req))
  } catch (error) {
    console.error('[plan-api]', error)
    return json(502, { error: 'The AI planner did not return a valid plan.' })
  }
}
