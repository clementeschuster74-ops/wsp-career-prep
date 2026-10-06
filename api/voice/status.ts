// GET /api/voice/status: whether the ElevenLabs voice is set up.
import { voiceConfigured } from '../../server/voice.js'
import { json } from '../_json.js'

export function GET() {
  return json(200, { voice: voiceConfigured() })
}
