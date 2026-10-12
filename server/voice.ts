import { aiDisabled, requestContext } from './request.js'

// The interviewer's voice: ElevenLabs text-to-speech, on the server so the API key never reaches
// the browser. The browser falls back to its built-in voice when this isn't set up or fails.

// v4 Turbo is ElevenLabs' most expressive real-time model: it lifts at the end of a question
// the way an interviewer would, at only slightly more latency than Flash. Overridable with
// ELEVENLABS_MODEL.
const MODEL = () => process.env.ELEVENLABS_MODEL || 'eleven_v4_turbo'

// Lower stability and some style give a more natural rise and fall than the steady default.
const VOICE_SETTINGS = { stability: 0.3, similarity_boost: 0.75, style: 0.3 }

export const voiceConfigured = () =>
  !aiDisabled() && !!process.env.ELEVENLABS_API_KEY && !!process.env.ELEVENLABS_VOICE_ID

// Streams MP3 audio for `text` in the configured voice.
export async function speak(text: string): Promise<Response> {
  if (aiDisabled()) throw new Error('AI unavailable.')
  const context = requestContext.getStore()
  if (context) context.usage.provider = 'elevenlabs'
  const signal = AbortSignal.any([
    AbortSignal.timeout(28_000),
    ...(context ? [context.signal] : []),
  ])
  signal.throwIfAborted()
  const voice = process.env.ELEVENLABS_VOICE_ID
  const res = await fetch(
    `https://api.elevenlabs.io/v1/text-to-speech/${voice}/stream?output_format=mp3_44100_128`,
    {
      method: 'POST',
      signal,
      redirect: 'error',
      headers: {
        'xi-api-key': process.env.ELEVENLABS_API_KEY ?? '',
        'Content-Type': 'application/json',
        Accept: 'audio/mpeg',
      },
      body: JSON.stringify({
        text: text.slice(0, 2000),
        model_id: MODEL(),
        voice_settings: VOICE_SETTINGS,
      }),
    },
  )
  if (!res.ok || !res.body) {
    await res.body?.cancel()
    throw new Error('Voice unavailable.')
  }
  return res
}
