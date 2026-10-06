// POST /api/voice: the interviewer's line as streamed MP3 from ElevenLabs (server/voice.ts),
// passed along as it arrives so playback can start before it's all generated.
import { speak, voiceConfigured } from '../../server/voice.js'
import { body } from '../_json.js'

export async function POST(request: Request) {
  if (!voiceConfigured()) return new Response(null, { status: 503 })
  try {
    const { text } = await body<{ text?: string }>(request)
    const audio = await speak(String(text ?? ''))
    return new Response(audio.body, { headers: { 'Content-Type': 'audio/mpeg' } })
  } catch (error) {
    console.error('[voice-api]', error)
    return new Response(null, { status: 502 })
  }
}
