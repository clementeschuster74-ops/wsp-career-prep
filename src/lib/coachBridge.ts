import orbCss from '@/components/questions/Orb.css?inline'
import { endNote, LiveVoice, voiceUnavailable } from './liveVoice'
import { OpenAIRecognition, playLine } from './openaiVoice'
import { paceOrb } from './orb'
import { navigate } from './router'
import { startWaveform } from './waveform'

// Hands a request to the embedded Coach (the AI Coach's Ask mode) from elsewhere in the app: the
// AI Coach start screen, or a question page. CoachWorkspace takes it once the Coach frame is ready.
// Ask lives outside /coach/: the workspace gateway serves the Coach's own files under that path.
export const ASK_PATH = '/ask'

export type CoachRequest =
  | { kind: 'ask'; text: string; files?: CoachFile[] } // start a new chat with this message
  | { kind: 'question'; id: string; answerShown: boolean } // a chat about one bank question
  | { kind: 'thread'; id: string } // one of the Coach's own chats (the sidebar's)
  | { kind: 'pin'; id: string; pinned: boolean } // pin or unpin one, from wherever you are

// Files sent with an Ask message, staged as the Coach's own composer stages them: .txt, .md, .csv
// or .json, up to 12 KB each and three at a time, read as text. The Coach wraps them and the
// message into one request of at most 8,000 characters; WRAPPER rounds up its fixed text.
export type CoachFile = { name: string; type: string; size: number; content: string }
export const COACH_FILE_ACCEPT =
  '.txt,.md,.csv,.json,text/plain,text/markdown,text/csv,application/json'
const MAX_FILES = 3
export const MAX_FILE_BYTES = 12 * 1024
const WRAPPER = 200
export const TOO_LARGE =
  'Attached text is too large for one Coach request. Remove a file or shorten your message.'

export const tooLarge = (text: string, files: CoachFile[]) =>
  files.length > 0 && JSON.stringify(files).length + text.trim().length + WRAPPER > 8000

// The files with `picked` added, or why they can't be.
export async function addCoachFiles(
  files: CoachFile[],
  picked: File[],
  text: string,
): Promise<CoachFile[] | string> {
  if (files.length + picked.length > MAX_FILES) return `Attach up to ${MAX_FILES} files at a time.`
  if (picked.some((f) => !/\.(txt|md|csv|json)$/i.test(f.name) || f.size > MAX_FILE_BYTES))
    return 'Supported files are .txt, .md, .csv, and .json up to 12 KB each.'
  try {
    const added = await Promise.all(
      picked.map(async (f) => ({
        name: f.name.slice(0, 120),
        type: f.type || 'text/plain',
        size: f.size,
        content: await f.text(),
      })),
    )
    const next = [...files, ...added]
    return tooLarge(text, next) ? TOO_LARGE : next
  } catch {
    return 'Could not read the selected files. Try selecting them again.'
  }
}

// What the Coach frame (same origin, coach/embedded.js) calls in this page: the student's progress
// summary (./coachContext, loaded on demand: it needs the question data) for each chat request; the
// app's waveform for its recorder; GPT-Live for its voice button, so the tab keeps one voice
// session (shared with the AI Coach start) and the audio plays in this page; and the voice orb's
// look and pace, for the small orb in its pill while voice is on; and the app's dictation (OpenAI
// transcription, in the browser recognizer's shape) and spoken lines (OpenAI's voice) for the
// Coach's own mic button and read-aloud.
declare global {
  interface Window {
    wspCoachContext?: () => Promise<string>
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
window.wspCoachContext = () => import('./coachContext').then((m) => m.coachContext())
window.wspWaveform = startWaveform
window.wspLiveVoice = { LiveVoice, voiceUnavailable, endNote }
window.wspOrb = { css: orbCss, pace: paceOrb }
window.wspRecognition = OpenAIRecognition
window.wspSpeak = playLine

let pending: CoachRequest | null = null
const announce = () => window.dispatchEvent(new Event('wsp-coach-request'))

export function openCoach(request: CoachRequest | null = null) {
  pending = request
  navigate(ASK_PATH)
  // Navigating to the page already open changes nothing, so tell CoachWorkspace directly.
  announce()
}

// Pins or unpins a Coach chat without leaving the page: the Coach frame takes it in the background
// (App loads it if it isn't yet), and the sidebar's lists follow the Coach's sync channel.
export function pinCoachChat(id: string, pinned: boolean) {
  pending = { kind: 'pin', id, pinned }
  announce()
}

// The pending request, if it's one of `kinds` (any kind when not given).
export function takeCoachRequest(kinds?: CoachRequest['kind'][]) {
  const request = pending
  if (request && kinds && !kinds.includes(request.kind)) return null
  pending = null
  return request
}
