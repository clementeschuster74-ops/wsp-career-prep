import { aiPost, withAnswer } from './aiTransport'
import { withLearner } from './withLearner'
import {
  coordinatorReply,
  interviewAnswerReply,
  interviewFollowUpReply,
  interviewSummaryReply,
  validReply,
} from '@/data/aiReplies'
import type { Question, QuestionInfo } from '@/data/questionMeta'

// Calls the mock interviewer (server/interview.ts, via the dev server). Every call returns null
// when AI isn't available, so the interview falls back to rule-based scoring and plain lines.

type Turn = { from: 'coach' | 'student'; text: string }
// The question and its answer framework, to judge delivery against.
const payload = (x: Question) => ({
  q: x.q,
  a: x.a,
  keyPoints: x.keyPoints ?? [],
  ...(x.framework?.length ? { framework: x.framework } : {}),
})
export type Format = 'coffee-chat' | 'resume-story'

type OnText = (soFar: string) => void
const post = <T>(
  body: unknown,
  valid: (value: unknown) => boolean,
  signal?: AbortSignal,
  onText?: OnText,
) => aiPost<T>('/api/interview', body, 30_000, valid, signal, onText)
// The answer and summary turns carry the student model, so follow-ups and the assessment can be
// tailored to them; scoring never depends on it.
const postTailored = async <T>(
  body: object,
  valid: (value: unknown) => boolean,
  signal?: AbortSignal,
  onText?: OnText,
) => post<T>(await withLearner(body), valid, signal, onText)
const count = (x: Question) => (x.keyPoints ?? []).filter((p) => !/^Watch out:/i.test(p)).length

// The mock asks from question metadata; the ideal answer loads when the student answers.
export const aiInterviewAnswer = (
  role: string,
  x: Question | QuestionInfo,
  turn: {
    followUps: boolean
    last: boolean
    history: Turn[]
    answer: string
    format?: Format
    // The answer ran well past the time it should take: the interviewer cuts in.
    long?: boolean
  },
  allowed?: () => boolean,
  onText?: OnText,
) =>
  withAnswer(
    x,
    30_000,
    (question, signal) =>
      postTailored<{
        results: ('hit' | 'partial' | 'missed')[]
        takeaway: string
        delivery?: 'pass' | 'fail'
        follow_up: string
        reply: string
      }>(
        { kind: 'answer', role, question: payload(question), ...turn },
        (value) => validReply(interviewAnswerReply(count(question)), value),
        signal,
        onText,
      ),
    allowed,
  )

export const aiInterviewFollowUp = (
  role: string,
  x: Question | QuestionInfo,
  turn: { last: boolean; history: Turn[]; answer: string; format?: Format },
  allowed?: () => boolean,
  onText?: OnText,
) =>
  withAnswer(
    x,
    30_000,
    (question, signal) =>
      post<{ results: ('hit' | 'partial' | 'missed')[]; takeaway: string; reply: string }>(
        {
          kind: 'followup',
          role,
          question: payload(question),
          ...turn,
        },
        (value) => validReply(interviewFollowUpReply(count(question)), value),
        signal,
        onText,
      ),
    allowed,
  )

export const aiInterviewSummary = (
  role: string,
  answers: { q: string; score: number; takeaway: string; delivery?: 'pass' | 'fail' }[],
  format?: Format,
  onText?: OnText,
) =>
  postTailored<{ overall: string; strengths: string[]; improve: string[] }>(
    {
      kind: 'summary',
      role,
      answers,
      ...(format ? { format } : {}),
    },
    (value) => validReply(interviewSummaryReply, value),
    undefined,
    onText,
  )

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
export const aiCoordinator = (
  req: {
    message: string
    answering: string | null
    role: string
    setup: Record<string, unknown>
    roles: string[]
    topics: string[]
    lists: Record<'needs-work' | 'starred' | 'not-tried', number>
    history: Turn[]
  },
  onText?: OnText,
) =>
  post<CoordinatorReply>(
    { kind: 'coordinator', ...req },
    (value) => validReply(coordinatorReply(req.roles, req.topics), value),
    undefined,
    onText,
  )
