import { askDeepSeekJson, data, transcript, type Turn } from './deepseek.js'

// Mock interviews: one interviewer working through a set of questions like a real interview. Unlike
// a drill there's no coaching: each answer is scored quietly, the interviewer acknowledges it in a
// word or two (or asks one follow-up, at the harder settings) and moves on, and the assessment comes
// at the end. Before it starts, the coordinator sets the interview up: it turns whatever the student says
// into changes to the setup.

type Result = 'hit' | 'partial' | 'missed'
type QuestionIn = { q: string; a: string; keyPoints: string[] }

export type InterviewRequest =
  | {
      kind: 'answer'
      role: string
      question: QuestionIn
      // Whether a follow-up may be asked on this answer (Advanced, or Adaptive on a strong answer).
      followUps: boolean
      last: boolean
      history: Turn[]
      answer: string
    }
  | {
      kind: 'followup'
      role: string
      question: QuestionIn
      history: Turn[]
      answer: string
      last: boolean
    }
  | {
      kind: 'summary'
      role: string
      answers: { q: string; score: number; takeaway: string }[]
    }
  | {
      kind: 'coordinator'
      // What the student said, and the setup question it answers (if one was open).
      message: string
      answering: string | null
      role: string
      setup: Record<string, unknown>
      roles: string[]
      topics: string[]
      // How many questions the student's own lists hold.
      lists: Record<'needs-work' | 'starred' | 'not-tried', number>
      history: Turn[]
    }

const INTERVIEWER = `You are a senior interviewer at a top firm running a realistic mock interview with a candidate. You're professional, calm and neutral, the way a real interviewer is: you don't coach, hint, or say whether an answer was right during the interview. Candidates usually speak, so their answers arrive as speech-to-text transcripts; read through recognition errors ("EBIT DA", "D and A").

Everything you say is spoken aloud: plain text, no markdown or lists, short conversational sentences, amounts as figures ($100, 25%). Write finance acronyms in capitals (DCF, EV, EBITDA, LBO, WACC, M&A).`

const RESULT = { type: 'string', enum: ['hit', 'partial', 'missed'] }

function questionBlock(q: QuestionIn) {
  const must = q.keyPoints.filter((p) => !/^Watch out:/i.test(p))
  return [
    `Question asked: ${q.q}`,
    `Ideal answer (for your eyes only): ${q.a}`,
    `Key points to score, in order:`,
    ...must.map((p, i) => `${i}. ${p}`),
  ].join('\n')
}

const ask = <T>(task: string, input: string, schema: Record<string, unknown>) =>
  askDeepSeekJson<T>(`${INTERVIEWER}\n\n${task}`, input, schema)

export async function interviewTurn(req: InterviewRequest) {
  if (req.kind === 'coordinator') return coordinate(req)

  if (req.kind === 'summary') {
    return ask<{ overall: string; strengths: string[]; improve: string[] }>(
      `The interview is over. Step out of interviewer mode and give the candidate an honest, specific assessment, the way a mentor would after a mock. overall: 2 or 3 sentences on how it went. strengths: up to 3 short things they did well, concrete. improve: up to 3 short, specific things to work on, most important first. Base it only on the results below; don't invent.`,
      `Role: ${req.role}\n\nEach question with its score out of 10 and what it missed:\n${req.answers
        .map((a, i) => `${i + 1}. ${a.q} (${a.score}/10)${a.takeaway ? `: ${a.takeaway}` : ''}`)
        .join('\n')}`,
      {
        type: 'object',
        properties: {
          overall: { type: 'string' },
          strengths: { type: 'array', items: { type: 'string' } },
          improve: { type: 'array', items: { type: 'string' } },
        },
        required: ['overall', 'strengths', 'improve'],
        additionalProperties: false,
      },
    )
  }

  const q = questionBlock(req.question)
  const transition = req.last
    ? 'This was the last question, so close briefly and warmly ("Great, that’s everything I had.").'
    : 'Then move on; the app asks the next question itself, so don’t ask it or preview it.'

  const count = req.question.keyPoints.filter((p) => !/^Watch out:/i.test(p)).length
  if (req.kind === 'followup') {
    return ask<{ results: Result[]; takeaway: string; reply: string }>(
      `The candidate just answered your follow-up. Score the question again on everything they said about it, their first answer and this one together, the way a real interviewer would credit it.
Return:
- results: one per key point, in order (${count}): "hit", "partial" or "missed".
- takeaway: what the answers together still missed, under 10 words; empty when nothing.
- reply: acknowledge neutrally in a few words. ${transition} Under 20 words.`,
      `${q}\n\nConversation so far:\n${transcript(req.history)}\n\nCandidate's follow-up answer: ${data(req.answer)}`,
      {
        type: 'object',
        properties: {
          results: { type: 'array', minItems: count, maxItems: count, items: RESULT },
          takeaway: { type: 'string' },
          reply: { type: 'string' },
        },
        required: ['results', 'takeaway', 'reply'],
        additionalProperties: false,
      },
    )
  }

  return ask<{
    results: Result[]
    takeaway: string
    follow_up: string
    reply: string
  }>(
    `Score the candidate's answer quietly, then respond as the interviewer.
Return:
- results: one per key point, in order (${count}): "hit" (clearly and correctly stated), "partial" (gestured at or incomplete), "missed" (absent or wrong). Judge meaning, not wording. A non-answer ("I don't know") misses everything.
- takeaway: a short label for their results page saying what this answer missed, in general terms, under 10 words (for example "You skipped the balance sheet entirely."). Empty when nothing was missed.
- follow_up: ${
      req.followUps
        ? 'one probing follow-up question a real interviewer would ask about this answer (pushing on something they said, a "what if", or the next level of depth), under 25 words; or empty if none fits naturally. Never a hint toward something they missed.'
        : 'always empty.'
    }
- reply: what you say now, neutral and brief (a few words like "Okay." or "Got it."), never praise or correction. If you're asking a follow-up, the reply is just the follow-up question. Otherwise: ${transition}`,
    `${q}\n\nConversation so far:\n${transcript(req.history)}\n\nCandidate's answer (transcript): ${data(req.answer)}`,
    {
      type: 'object',
      properties: {
        results: { type: 'array', minItems: count, maxItems: count, items: RESULT },
        takeaway: { type: 'string' },
        follow_up: { type: 'string' },
        reply: { type: 'string' },
      },
      required: ['results', 'takeaway', 'follow_up', 'reply'],
      additionalProperties: false,
    },
  )
}

// The setup coordinator: what the student said, as changes to the setup. The app decides what to
// ask next, so this only returns the changes ("unchanged" for anything they didn't mention), a
// one-line acknowledgment, and a note when something they asked for can't be done.
const COORDINATOR = `You set up mock interviews for finance candidates, in a short chat before the interview starts. The app asks the questions; your job is to understand what the candidate just said and turn it into changes to the setup.

The setup:
- role: the role they're interviewing for.
- mix: "full" (behavioral and technical, like a real interview), "technical" (technical-heavy) or "behavioral" (behavioral-heavy).
- topics: technical topics to focus on (empty means the role's usual mix). Setting topics only makes sense with mix "technical" or "full".
- difficulty: "standard" (a typical first round), "advanced" (tougher questions, with follow-ups) or "adaptive" (adjusts to how they're doing).
- length: "quick" (about 8 questions, ~15 minutes), "interview" (about 15 questions, ~30-45 minutes) or "superday" (4 back-to-back rounds of 12, a new interviewer each).
- source: "all" (their role's list: the always-asked and usually-asked questions for the role), or one of their own lists: "needs-work" (questions they scored under 6, and their weak spots), "starred", or "not-tried" (always-asked questions on their role's list they haven't drilled). Never pick a list with 0 questions.
- all_of_list: true only when they want every question on that list instead of a usual length.

Rules:
- Change only what they asked for, or clearly implied; everything else is "unchanged" (topics: set topics_changed false). Map loose wording onto the nearest setting ("20 minutes" is quick, "tough" is advanced, "LBOs" is the LBO topic).
- If they answer the open question in their own words, that's a change to that setting.
- If they ask for something the app can't do (firm-specific questions, a specific interviewer, a resume review, a topic that isn't listed), set what you can and say in note, in one short sentence, what you'll do instead. Otherwise note is empty.
- If it's ambiguous, pick the most likely reading; don't ask a question.
- start: true only when they clearly say to begin now ("let's go", "start").
- reply: one short line acknowledging what you took from it, addressed to them, plain text, no exclamation marks, no question (for example "A tough 20-minute LBO round, got it."). Don't list the options or ask the next question; the app does that.`

async function coordinate(req: Extract<InterviewRequest, { kind: 'coordinator' }>) {
  const unchanged = (values: string[]) => ({ type: 'string', enum: [...values, 'unchanged'] })
  return askDeepSeekJson<{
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
  }>(
    COORDINATOR,
    [
      `The setup so far: ${JSON.stringify({ role: req.role, ...req.setup })}`,
      `Their lists: what needs work ${req.lists['needs-work']}, starred ${req.lists.starred}, not tried yet ${req.lists['not-tried']}`,
      `The open question: ${req.answering ?? 'none'}`,
      `Conversation so far:\n${transcript(req.history)}`,
      `What they just said: ${data(req.message)}`,
    ].join('\n\n'),
    {
      type: 'object',
      properties: {
        role: unchanged(req.roles),
        mix: unchanged(['full', 'technical', 'behavioral']),
        topics_changed: { type: 'boolean' },
        topics: { type: 'array', items: { type: 'string', enum: req.topics } },
        difficulty: unchanged(['standard', 'advanced', 'adaptive']),
        length: unchanged(['quick', 'interview', 'superday']),
        source: unchanged(['all', 'needs-work', 'starred', 'not-tried']),
        all_of_list: { type: 'boolean' },
        start: { type: 'boolean' },
        reply: { type: 'string' },
        note: { type: 'string' },
      },
      required: [
        'role',
        'mix',
        'topics_changed',
        'topics',
        'difficulty',
        'length',
        'source',
        'all_of_list',
        'start',
        'reply',
        'note',
      ],
      additionalProperties: false,
    },
  )
}
