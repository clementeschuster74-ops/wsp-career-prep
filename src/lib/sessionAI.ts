import { aiPost } from './aiTransport'
import { withLearner } from './withLearner'
import { sessionReply, validReply } from '@/data/aiReplies'
import type { ConceptRecord } from '@/data/focus'
import type { SessionStatus, SyllabusItem } from '@/data/syllabus'

// Calls the study-session tutor (server/session.ts, via the dev server). Returns null when AI
// isn't available, so the session falls back to its scripted replies.
export type SessionReply = {
  reply: string
  current: string
  updates: { concept: string; status: SessionStatus }[]
}

export async function aiSession(
  body: {
    lesson: { title: string; intro: string }
    syllabus: SyllabusItem[]
    status: Record<string, SessionStatus>
    current: string | null
    onCurrent?: number
    focus: SyllabusItem | null
    // The student's drill record on these concepts, and the drill the session was opened from.
    record: ConceptRecord[]
    fromDrill: { number: string; q: string; score: number; takeaway: string } | null
    inline?: boolean
    history: { from: 'coach' | 'student'; text: string }[]
    text: string
    // A question from the bank attached to this turn, and whether the student has seen its answer.
    attached?: { number: string; q: string; a: string; answerShown: boolean } | null
    // Text files the student attached to this message.
    files?: { name: string; content: string }[]
  },
  signal?: AbortSignal,
  onText?: (soFar: string) => void,
): Promise<SessionReply | null> {
  const ids = [...body.syllabus.map((item) => item.id), ...(body.focus ? [body.focus.id] : [])]
  return aiPost<SessionReply>(
    '/api/session',
    await withLearner(body),
    30_000,
    (value) => validReply(sessionReply(ids), value),
    signal,
    onText,
  )
}
