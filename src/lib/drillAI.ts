import type { PointResult } from '@/data/drill'
import { noteOf } from '@/data/progress'
import type { Question } from '@/data/questions'

// Calls the drill's AI endpoint (server/drill.ts, via the dev server). Every call returns null
// when AI isn't available (no key, no server, offline, an error, or a slow reply) so the drill can
// fall back to its rule-based scoring and keep going.

type Turn = { from: 'coach' | 'student'; text: string }
type Scored = { point: string; result: PointResult }

export type AIAttempt = {
  quality: 'strong' | 'partial' | 'wrong' | 'non_answer' | 'fragment'
  results: PointResult[]
  notes: string[]
  fell_into_trap: boolean
  takeaway: string
  missed: string[]
  reply: string
}

// The question, and the student's own note on it so the Coach can build on it.
const payload = (x: Question) => {
  const note = noteOf(x.id)
  return { q: x.q, a: x.a, keyPoints: x.keyPoints ?? [], ...(note ? { note } : {}) }
}

async function post<T>(body: unknown): Promise<T | null> {
  const abort = new AbortController()
  const timer = setTimeout(() => abort.abort(), 25_000)
  try {
    const res = await fetch('/api/drill', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
      signal: abort.signal,
    })
    return res.ok ? ((await res.json()) as T) : null
  } catch {
    return null
  } finally {
    clearTimeout(timer)
  }
}

export const aiAttempt = (
  x: Question,
  turn: {
    attempt: 1 | 2
    final: boolean
    helped: boolean
    nudged?: boolean
    history: Turn[]
    answer: string
  },
) => post<AIAttempt>({ kind: 'attempt', question: payload(x), ...turn })

export const aiChat = (x: Question, points: Scored[], history: Turn[], text: string) =>
  post<{ reply: string; off_topic: boolean; wants_retry: boolean }>({
    kind: 'chat',
    question: payload(x),
    points,
    history,
    text,
  })

export const aiExplain = (x: Question, history: Turn[]) =>
  post<{ explanation: string }>({ kind: 'explain', question: payload(x), history })
