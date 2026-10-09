import type { ConceptRecord } from '@/data/focus'
import type { SessionStatus, SyllabusItem } from '@/data/syllabus'

// Calls the study-session tutor (server/session.ts, via the dev server). Returns null when AI
// isn't available, so the session falls back to its scripted replies.
export type SessionReply = {
  reply: string
  current: string
  updates: { concept: string; status: SessionStatus }[]
}

export async function aiSession(body: {
  lesson: { title: string; intro: string }
  syllabus: SyllabusItem[]
  status: Record<string, SessionStatus>
  current: string | null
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
}): Promise<SessionReply | null> {
  const abort = new AbortController()
  const timer = setTimeout(() => abort.abort(), 30_000)
  try {
    const res = await fetch('/api/session', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
      signal: abort.signal,
    })
    return res.ok ? ((await res.json()) as SessionReply) : null
  } catch {
    return null
  } finally {
    clearTimeout(timer)
  }
}
