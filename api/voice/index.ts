import { speak, voiceConfigured } from '../../server/voice.js'
import { checkVoice } from '../../server/validation.js'
import { endpoint } from '../../server/request.js'

export const POST = (request: Request) =>
  endpoint(request, voiceConfigured, checkVoice, async ({ text }) => {
    const audio = await speak(text)
    return new Response(audio.body, { headers: { 'Content-Type': 'audio/mpeg' } })
  })
