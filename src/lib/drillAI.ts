import { aiPost, withAnswer } from './aiTransport'
import { withLearner } from './withLearner'
import { drillAttemptReply, drillChatReply, drillExplainReply, validReply } from '@/data/aiReplies'
import type { PointResult } from '@/data/drill'
import { noteOf } from '@/data/progress'
import type { Question, QuestionInfo } from '@/data/questionMeta'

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
  delivery?: 'pass' | 'fail'
  delivery_note?: string
  reply: string
}

// The question, its answer framework (to judge delivery against), and the student's own note on it
// so the Coach can build on it.
const payload = (x: Question) => {
  const note = noteOf(x.id)
  return {
    q: x.q,
    a: x.a,
    keyPoints: x.keyPoints ?? [],
    ...(x.framework?.length ? { framework: x.framework } : {}),
    // The server takes a note of up to 16,000 characters (server/validation.ts); a merged one can be longer.
    ...(note ? { note: note.slice(0, 16_000) } : {}),
  }
}

// Every drill call carries the student model, so the coaching can be tailored to them.
const post = async <T>(
  body: object,
  valid: (value: unknown) => boolean,
  signal?: AbortSignal,
  onText?: (soFar: string) => void,
) => aiPost<T>('/api/drill', await withLearner(body), 25_000, valid, signal, onText)
const count = (x: Question) => (x.keyPoints ?? []).filter((p) => !/^Watch out:/i.test(p)).length

export const aiAttempt = (
  x: Question | QuestionInfo,
  turn: {
    attempt: 1 | 2
    final: boolean
    helped: boolean
    nudged?: boolean
    history: Turn[]
    answer: string
  },
  allowed?: () => boolean,
  onText?: (soFar: string) => void,
) => {
  const attempt = (question: Question, signal?: AbortSignal) =>
    post<AIAttempt>(
      { kind: 'attempt', question: payload(question), ...turn },
      (value) =>
        validReply(
          drillAttemptReply(turn.attempt === 2 && !turn.helped && !turn.nudged, count(question)),
          value,
        ),
      signal,
      onText,
    )
  // Placement keeps its rubric immediately; loading the ideal answer shares its existing deadline.
  return withAnswer(x, 25_000, attempt, allowed)
}

export const aiChat = (
  x: Question,
  points: Scored[],
  history: Turn[],
  message: string,
  onText?: (soFar: string) => void,
) =>
  post<{ reply: string; off_topic: boolean; wants_retry: boolean }>(
    {
      kind: 'chat',
      question: payload(x),
      // Only what the server takes: a point scored by AI also carries a note, and one unknown field
      // gets the whole request refused.
      points: points.map(({ point, result }) => ({ point, result })),
      history,
      text: message,
    },
    (value) => validReply(drillChatReply, value),
    undefined,
    onText,
  )

export const aiExplain = (x: Question, history: Turn[], onText?: (soFar: string) => void) =>
  post<{ explanation: string }>(
    { kind: 'explain', question: payload(x), history },
    (value) => validReply(drillExplainReply, value),
    undefined,
    onText,
  )
