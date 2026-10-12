import { aiPost } from './aiTransport'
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
  reply: string
}

// The question, and the student's own note on it so the Coach can build on it.
const payload = (x: Question) => {
  const note = noteOf(x.id)
  return { q: x.q, a: x.a, keyPoints: x.keyPoints ?? [], ...(note ? { note } : {}) }
}

const post = <T>(body: unknown, valid: (value: unknown) => boolean, signal?: AbortSignal) =>
  aiPost<T>('/api/drill', body, 25_000, valid, signal)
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
    )
  if ('a' in x) return attempt(x)
  // Placement keeps its rubric immediately; loading the ideal answer shares its existing deadline.
  const abort = new AbortController()
  let timer: ReturnType<typeof setTimeout>
  const deadline = new Promise<null>((resolve) => {
    timer = setTimeout(() => {
      abort.abort()
      resolve(null)
    }, 25_000)
  })
  const loaded = import('@/data/questions')
    .then(({ questionById }) => {
      if (abort.signal.aborted || (allowed && !allowed())) return null
      const question = questionById(x.id)
      return question ? attempt(question, abort.signal) : null
    })
    .catch(() => null)
  return Promise.race([loaded, deadline]).finally(() => clearTimeout(timer))
}

export const aiChat = (x: Question, points: Scored[], history: Turn[], message: string) =>
  post<{ reply: string; off_topic: boolean; wants_retry: boolean }>(
    {
      kind: 'chat',
      question: payload(x),
      points,
      history,
      text: message,
    },
    (value) => validReply(drillChatReply, value),
  )

export const aiExplain = (x: Question, history: Turn[]) =>
  post<{ explanation: string }>({ kind: 'explain', question: payload(x), history }, (value) =>
    validReply(drillExplainReply, value),
  )
