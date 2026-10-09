import { navigate } from './router'

// Hands a request to the embedded Coach (the AI Coach's Ask mode) from elsewhere in the app: the
// AI Coach start screen, or a question page. CoachWorkspace takes it once the Coach frame is ready.
// Ask lives outside /coach/: the workspace gateway serves the Coach's own files under that path.
export const ASK_PATH = '/ask'

export type CoachRequest =
  | { kind: 'ask'; text: string } // start a new chat with this message
  | { kind: 'attach' } // open the Coach's question chooser
  | { kind: 'question'; id: string; answerShown: boolean } // a chat about one bank question
  // One of the Coach's own chats (the sidebar's Chats). The packaged Coach doesn't select it yet:
  // its relay (coach/embedded.js) drops the request, so /ask opens on the Coach's current chat.
  | { kind: 'thread'; id: string }

let pending: CoachRequest | null = null

export function openCoach(request: CoachRequest | null = null) {
  pending = request
  navigate(ASK_PATH)
  // Navigating to the page already open changes nothing, so tell CoachWorkspace directly.
  window.dispatchEvent(new Event('wsp-coach-request'))
}

export function takeCoachRequest() {
  const request = pending
  pending = null
  return request
}
