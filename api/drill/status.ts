// GET /api/drill/status: whether AI is set up (an API key in the environment).
import { aiConfigured } from '../../server/claude.js'
import { json } from '../_json.js'

export function GET() {
  return json(200, { ai: aiConfigured() })
}
