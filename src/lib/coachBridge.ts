import { navigate } from './router'

// Hands a request to the embedded Coach (the AI Coach's Ask mode) from elsewhere in the app: the
// AI Coach start screen, or a question page. CoachWorkspace takes it once the Coach frame is ready.
// Ask lives outside /coach/: the workspace gateway serves the Coach's own files under that path.
export const ASK_PATH = '/ask'

export type CoachRequest =
  | { kind: 'ask'; text: string; files?: CoachFile[] } // start a new chat with this message
  | { kind: 'attach' } // open the Coach's question chooser
  | { kind: 'question'; id: string; answerShown: boolean } // a chat about one bank question
  // One of the Coach's own chats (the sidebar's Chats). The packaged Coach doesn't select it yet:
  // its relay (coach/embedded.js) drops the request, so /ask opens on the Coach's current chat.
  | { kind: 'thread'; id: string }

// Files sent with an Ask message, staged as the Coach's own composer stages them: .txt, .md, .csv
// or .json, up to 12 KB each and three at a time, read as text. The Coach wraps them and the
// message into one request of at most 8,000 characters; WRAPPER rounds up its fixed text.
export type CoachFile = { name: string; type: string; size: number; content: string }
export const COACH_FILE_ACCEPT =
  '.txt,.md,.csv,.json,text/plain,text/markdown,text/csv,application/json'
const MAX_FILES = 3
const MAX_FILE_BYTES = 12 * 1024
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
