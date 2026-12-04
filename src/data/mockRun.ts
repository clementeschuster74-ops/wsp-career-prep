import type { Role } from './curriculum'
import { pickWording } from './drill'
import {
  FORMATS,
  interviewPool,
  pickNext,
  roundOpening,
  shapeOf,
  startTarget,
  type Lists,
  type MockSetup,
  type Target,
} from './mock'
import { newConversation, type MockInterview } from './progress'
import { questionByNumber, withText } from './questionText'

// Running a mock interview: the question it asks next, in one of the ways interviewers ask it.
// Apart from data/mock (what an interview is on, which Home reads to suggest one) because asking a
// question needs its wording, which Home loads without.

// The next question for an interview, or undefined when its round (or the pool) is used up.
export function nextQuestion(m: MockInterview, role: Role, lists: Lists) {
  const setup = m.setup as MockSetup
  const { perRound } = shapeOf(setup)
  const round = m.rounds.length - 1
  const slot = m.rounds[round]?.answers.length ?? 0
  if (slot >= perRound) return undefined
  // A format asks its script, in order
  if (setup.format) {
    const x = questionByNumber(FORMATS[setup.format].script[slot] ?? '')
    return x && { question: x, asked: x.q }
  }
  const { pool, own, toppedUp } = interviewPool(setup, role, lists)
  const used = new Set(
    m.rounds.flatMap((r) => r.answers.map((a) => questionByNumber(a.number)?.id ?? '')),
  )
  if (m.current) used.add(questionByNumber(m.current.number)?.id ?? '')
  const x = pickNext({
    pool,
    used,
    role,
    target: m.target as Target,
    mix: setup.mix,
    slot,
    perRound,
    preferred: toppedUp && own ? new Set(own.map((q) => q.id)) : undefined,
  })
  return x && { question: x, asked: pickWording(withText(x), lists.drills[x.id]?.asked) }
}

// A new interview: its record, opening on the first question.
export function startMock(setup: MockSetup, role: Role, lists: Lists): MockInterview {
  const { id, startedAt } = newConversation()
  const m: MockInterview = {
    id,
    role,
    setup,
    startedAt,
    updatedAt: startedAt,
    done: false,
    target: startTarget(setup.difficulty),
    rounds: [{ turns: [], answers: [] }],
  }
  const first = nextQuestion(m, role, lists)
  const opening = roundOpening(m, 0)
  m.rounds[0].turns.push({ from: 'coach', text: first ? `${opening} ${first.asked}` : opening })
  if (first)
    m.current = {
      number: first.question.number,
      asked: first.asked,
      followUp: false,
      at: startedAt,
    }
  return m
}
