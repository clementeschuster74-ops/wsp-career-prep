import type { Question } from '@/data/questions'

// Calls the mock interviewer (server/interview.ts, via the dev server). Every call returns null
// when AI isn't available, so the interview falls back to rule-based scoring and plain lines.

type Turn = { from: 'coach' | 'student'; text: string }
const payload = (x: Question) => ({ q: x.q, a: x.a, keyPoints: x.keyPoints ?? [] })

async function post<T>(body: unknown): Promise<T | null> {
  const abort = new AbortController()
  const timer = setTimeout(() => abort.abort(), 30_000)
  try {
    const res = await fetch('/api/interview', {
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

export const aiInterviewAnswer = (
  role: string,
  x: Question,
  turn: { followUps: boolean; last: boolean; history: Turn[]; answer: string },
) =>
  post<{
    results: ('hit' | 'partial' | 'missed')[]
    takeaway: string
    follow_up: string
    reply: string
  }>({ kind: 'answer', role, question: payload(x), ...turn })

export const aiInterviewFollowUp = (
  role: string,
  x: Question,
  turn: { last: boolean; history: Turn[]; answer: string },
) =>
  post<{ results: ('hit' | 'partial' | 'missed')[]; takeaway: string; reply: string }>({
    kind: 'followup',
    role,
    question: payload(x),
    ...turn,
  })

export const aiInterviewSummary = (
  role: string,
  answers: { q: string; score: number; takeaway: string }[],
) =>
  post<{ overall: string; strengths: string[]; improve: string[] }>({
    kind: 'summary',
    role,
    answers,
  })

// The setup coordinator: what the student said, as changes to the setup ("unchanged" for the rest).
export type CoordinatorReply = {
  role: string
  mix: string
  topics_changed: boolean
  topics: string[]
  difficulty: string
  length: string
  source: string
  all_of_list: boolean
  start: boolean
  reply: string
  note: string
}
export const aiCoordinator = (req: {
  message: string
  answering: string | null
  role: string
  setup: Record<string, unknown>
  roles: string[]
  topics: string[]
  lists: Record<'needs-work' | 'starred' | 'not-tried', number>
  history: Turn[]
}) => post<CoordinatorReply>({ kind: 'coordinator', ...req })
