// POST /api/drill: one drill turn (server/drill.ts). The hosted twin of the dev server's route.
import { deepseekConfigured } from '../../server/deepseek.js'
import { drillTurn, type DrillRequest } from '../../server/drill.js'
import { body, json } from '../_json.js'

export async function POST(request: Request) {
  if (!deepseekConfigured()) return json(503, {})
  try {
    return json(200, await drillTurn(await body<DrillRequest>(request)))
  } catch (error) {
    console.error('[drill-api]', error)
    return json(502, { error: 'The AI request failed.' })
  }
}
