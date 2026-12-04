import orbCss from '@/components/questions/Orb.css?inline'
import { endNote, LiveVoice, voiceUnavailable } from './liveVoice'
import { OpenAIRecognition, playLine } from './openaiVoice'
import { paceOrb } from './orb'
import { startWaveform } from './waveform'

// The app's voice, as the Coach frame (same origin, coach/embedded.js) calls it in this page: the
// app's waveform for its recorder; GPT-Live for its voice button, so the tab keeps one voice
// session (shared with the AI Coach start) and the audio plays in this page; the voice orb's look
// and pace, for the small orb in its pill while voice is on; and the app's dictation (OpenAI
// transcription, in the browser recognizer's shape) and spoken lines (OpenAI's voice) for the
// Coach's own mic button and read-aloud.
//
// The frame reads some of these as it starts, so this file loads before the frame does (App), and
// with it rather than with the app's frame: no other page needs voice before it is opened.
declare global {
  interface Window {
    wspWaveform?: typeof startWaveform
    wspLiveVoice?: {
      LiveVoice: typeof LiveVoice
      voiceUnavailable: typeof voiceUnavailable
      endNote: typeof endNote
    }
    wspOrb?: { css: string; pace: typeof paceOrb }
    wspRecognition?: typeof OpenAIRecognition
    wspSpeak?: typeof playLine
  }
}
window.wspWaveform = startWaveform
window.wspLiveVoice = { LiveVoice, voiceUnavailable, endNote }
window.wspOrb = { css: orbCss, pace: paceOrb }
window.wspRecognition = OpenAIRecognition
window.wspSpeak = playLine
