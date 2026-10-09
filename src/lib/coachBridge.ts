import { navigate } from './router'

// Hands a request to the embedded Coach (the AI Coach's Ask mode) from elsewhere in the app: the
// AI Coach start screen, or a question page. CoachWorkspace takes it once the Coach frame is ready.
// Ask lives outside /coach/: the workspace gateway serves the Coach's own files under that path.
export const ASK_PATH = '/ask'

export type CoachRequest =
  | { kind: 'ask'; text: string } // start a new chat with this message
  | { kind: 'attach' } // open the Coach's question chooser
  | { kind: 'question'; id: string; answerShown: boolean } // a chat about one bank question
  | { kind: 'thread'; id: string } // one of the Coach's own chats (the sidebar's)
  | { kind: 'pin'; id: string; pinned: boolean } // pin or unpin one, from wherever you are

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
