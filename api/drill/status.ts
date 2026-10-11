// GET /api/drill/status: whether AI is set up (a DeepSeek key in the environment).
import { deepseekConfigured } from '../../server/deepseek.js'
import { json } from '../_json.js'

export function GET() {
  return json(200, { ai: deepseekConfigured() })
}
