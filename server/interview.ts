import {
  interviewSummaryReply,
  interviewFollowUpReply,
  interviewAnswerReply,
  coordinatorReply,
} from '../src/data/aiReplies.js'
import { bandLabel } from '../src/data/questionMeta.js'
import { learnerBlock, USE_LEARNER } from './learner.js'
import { askDeepSeekJson, data, transcript, type Turn } from './deepseek.js'

// Mock interviews: one interviewer working through a set of questions like a real interview. Unlike
// a drill there's no coaching: each answer is scored quietly, the interviewer acknowledges it in a
// word or two (or asks one follow-up, at the harder settings) and moves on, and the assessment comes
// at the end. Before it starts, the coordinator sets the interview up: it turns whatever the student says
// into changes to the setup.

type Result = 'hit' | 'partial' | 'missed'
type QuestionIn = { q: string; a: string; keyPoints: string[]; framework?: string[] }
// A mock's format, when it isn't a standard interview: a casual networking call, or the resume
// walkthrough on its own.
type Format = 'coffee-chat' | 'resume-story' | undefined

export type InterviewRequest =
  | {
      kind: 'answer'
      role: string
      question: QuestionIn
      // Whether a follow-up may be asked on this answer (Advanced, Adaptive past the easy
      // questions, or always for the resume walkthrough).
      followUps: boolean
      last: boolean
      history: Turn[]
      answer: string
      format?: Format
      // The answer ran well past the time it should take.
      long?: boolean
      // The student model (src/data/learner.ts), untrusted data.
      learner?: Record<string, unknown>
    }
  | {
      kind: 'followup'
      role: string
      question: QuestionIn
      history: Turn[]
      answer: string
      last: boolean
      format?: Format
      learner?: Record<string, unknown>
    }
  | {
      kind: 'summary'
      role: string
      answers: { q: string; score: number; takeaway: string; delivery?: 'pass' | 'fail' }[]
      format?: Format
      learner?: Record<string, unknown>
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

const INTERVIEWER = `You are a senior interviewer at a top firm running a realistic mock interview with a candidate. You're professional, calm and neutral, the way a real interviewer is: you don't coach, hint, or say whether an answer was right during the interview. Candidates usually speak, so their answers arrive as speech-to-text transcripts; read through recognition errors ("EBIT DA", "D and A") without pointing them out.

Everything you say is spoken aloud: plain text, no markdown or lists, short conversational sentences, amounts as figures ($100, 25%). Write finance acronyms in capitals (DCF, EV, EBITDA, LBO, WACC, M&A). Always write Wall Street Prep in full, never WSP.`

// A coffee chat is a networking call, not an interview: a friendly analyst, a real conversation.
const COFFEE_CHAT = `This isn't a formal interview: it's a casual coffee chat, a networking call. You're a friendly, down-to-earth analyst at the firm, chatting with a student. Be warm and conversational: react naturally to what they say in a short line (still no grading or coaching), and keep it relaxed. If the candidate asks you questions, answer them briefly and genuinely in character as the analyst.`

const persona = (format: Format) =>
  format === 'coffee-chat' ? `${INTERVIEWER}\n\n${COFFEE_CHAT}` : INTERVIEWER

// The same standard as a drill's delivery (server/drill.ts), judged quietly here.
const DELIVERY = `How to judge delivery (separately from content):
- Content is the key points. Delivery is how the answer is built: does it lead with the right thing, go in a sensible order, and stay concise, the way an interviewer wants to hear it?
- When the question has an answer framework, judge the order against it: the steps don't need its wording, but the answer should move through them in roughly that order and lead where it leads. When there's no framework, judge only that it leads with the answer (no long wind-up) and isn't padded.
- "pass" or "fail". Fail only for a real structural problem a good interviewer would notice: buried the answer, jumped around so the logic is hard to follow, or rambled well past what the question needed. Don't fail for filler words, small hesitations, or speech-to-text noise; this is spoken, and natural speech is fine.
- Content and delivery are independent: a wrong answer can still be well built, and a complete one can be badly built.`

const LONG = `This answer ran well past the time it should take, so delivery is "fail", and your reply opens by cutting in the way a real interviewer would ("Let me stop you there." or "Okay, let me jump in."), then carries on as usual (with the follow-up question, if you ask one).`

// The app's own question and rubric, or a student's own: put in as data, like their answers.
function questionBlock(q: QuestionIn) {
  const must = q.keyPoints.filter((p) => !/^Watch out:/i.test(p))
  return [
    `Question asked: ${data(q.q)}`,
    `Ideal answer (for your eyes only): ${data(q.a)}`,
    `Key points to score, in order:`,
    ...must.map((p, i) => `${i}. ${data(p)}`),
    q.framework?.length
      ? `Answer framework (the order to say it in):\n${q.framework.map((f, i) => `${i + 1}. ${data(f)}`).join('\n')}`
      : 'Answer framework: none (judge delivery only on leading with the answer and not padding it).',
  ].join('\n')
}

// Added to the interviewer's instructions when the request carries the student model.
const INTERVIEWER_LEARNER = `You are also given what is known about the student's saved practice. Where it helps, steer a follow-up toward an area they are weak in, and tailor the closing assessment to it. The student model never changes how an answer is scored: judge each answer only against its key points and framework. ${USE_LEARNER}`

const ask = <T>(
  task: string,
  input: string,
  schema: Record<string, unknown>,
  format?: Format,
  learner?: Record<string, unknown>,
  rule?: { ok: (value: T) => boolean; reminder: string },
) =>
  askDeepSeekJson<T>(
    `${persona(format)}\n\n${task}${learner ? `\n\n${INTERVIEWER_LEARNER}` : ''}`,
    learner ? `${input}\n\n${learnerBlock(learner)}` : input,
    schema,
    undefined,
    rule,
  )

export async function interviewTurn(req: InterviewRequest) {
  if (req.kind === 'coordinator') return coordinate(req)

  if (req.kind === 'summary') {
    return ask<{ overall: string; strengths: string[]; improve: string[] }>(
      `The interview is over. Step out of interviewer mode and give the candidate an honest, specific assessment, the way a mentor would after a mock. overall: 2 or 3 sentences on how it went. strengths: up to 3 short things they did well, concrete. improve: up to 3 short, specific things to work on, most important first. Base it only on the results below; don't invent. Every point is about this interview's answers: never list practice habits, streaks or how much they've studied. Results show as Shaky, Almost There, or Nailed It; never mention numbers or scores out of 10. "Poorly built" means the answer was hard to follow (buried, jumbled or too long), even where it covered the points.${req.format === 'coffee-chat' ? ' This was a coffee chat, so judge it as networking: how clear and likable their story was, and how good their questions were.' : ''}`,
      `Role: ${data(req.role)}\n\nEach question with how it went and what it missed:\n${req.answers
        .map(
          (a, i) =>
            `${i + 1}. ${data(a.q)} (${bandLabel(a.score)}${a.delivery === 'fail' ? ', poorly built' : ''})${a.takeaway ? `: ${data(a.takeaway)}` : ''}`,
        )
        .join('\n')}`,
      interviewSummaryReply,
      req.format,
      req.learner,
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
      interviewFollowUpReply(count),
      req.format,
    )
  }

  // Whether the reply puts a question to the candidate, in either field (a coffee chat may chat).
  const asks = (v: { follow_up: string; reply: string }) =>
    !!v.follow_up || (req.format !== 'coffee-chat' && /\?\s*$/.test(v.reply))
  const out = await ask<{
    results: Result[]
    takeaway: string
    delivery?: 'pass' | 'fail'
    follow_up: string
    reply: string
  }>(
    `Score the candidate's answer quietly, then respond as the interviewer.

${DELIVERY}${req.long ? `\n${LONG}` : ''}

Return:
- results: one per key point, in order (${count}): "hit" (clearly and correctly stated), "partial" (gestured at or incomplete), "missed" (absent or wrong). Judge meaning, not wording. A non-answer ("I don't know") misses everything.
- takeaway: a short label for their results page saying what this answer missed, in general terms, under 10 words (for example "You skipped the balance sheet entirely."). Empty when nothing was missed, unless delivery fails: then say how to build the answer, in the framework's terms where there is one ("Lead with net income, then walk the cash.").
- delivery: "pass" or "fail", judged as above.
- follow_up: ${
      req.followUps
        ? req.format === 'resume-story'
          ? 'one follow-up question about something specific in their story (a choice they made, a result, a gap or a transition), under 25 words. This walkthrough always gets one: never empty.'
          : 'one probing follow-up question a real interviewer would ask about this answer (pushing on something they said, a "what if", or the next level of depth), under 25 words; or empty if none fits naturally. Never a hint toward something they missed.'
        : 'always empty.'
    }
- reply: what you say now, neutral and brief (a few words like "Okay." or "Got it."), never praise or correction. If you're asking a follow-up, the reply is just the follow-up question. Otherwise: ${transition}`,
    `${q}\n\nConversation so far:\n${transcript(req.history)}\n\nCandidate's answer (transcript): ${data(req.answer)}`,
    interviewAnswerReply(count),
    req.format,
    req.learner,
    // The app decides whether a follow-up is asked; a student's words can't add or skip one.
    {
      ok: (v) => (req.followUps ? req.format !== 'resume-story' || !!v.follow_up : !asks(v)),
      reminder: req.followUps
        ? 'follow_up must be one question, never empty, for this walkthrough.'
        : 'follow_up must be empty and reply must not ask a question: no follow-up is asked on this answer.',
    },
  )
  // A reply that still adds a follow-up the app didn't allow loses it, and the app's own line stands.
  return req.followUps || !asks(out) ? out : { ...out, follow_up: '', reply: '' }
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
- length: "quick" (about 8 questions, ~15 minutes), "interview" (about 15 questions, ~30-45 minutes) or "superday" (4 back-to-back rounds of 6, a new interviewer each, about an hour).
- source: "all" (their role's list: the always-asked and often-asked questions for the role), or one of their own lists: "needs-work" (questions they're Shaky on, and their weak spots), "starred", or "not-tried" (always-asked questions on their role's list they haven't drilled). Never pick a list with 0 questions.
- all_of_list: true only when they want every question on that list instead of a usual length.
- format: "coffee-chat" or "resume-story", when the setup so far has one. It's a fixed short script (a networking call, or the resume walkthrough), so any change to mix, topics, difficulty, length or source makes it a standard interview.

Rules:
- Change only what they asked for, or clearly implied; everything else is "unchanged" (topics: set topics_changed false). Map loose wording onto the nearest setting ("20 minutes" is quick, "tough" is advanced, "LBOs" is the LBO topic).
- If they answer the open question in their own words, that's a change to that setting.
- If they ask for something the app can't do (firm-specific questions, a specific interviewer, a resume review, a topic that isn't listed), set what you can and say in note, in one short sentence, what you'll do instead. Otherwise note is empty.
- If it's ambiguous, pick the most likely reading; don't ask a question.
- start: true only when they clearly say to begin now ("let's go", "start").
- reply: one short line acknowledging what you took from it, addressed to them, plain text, no exclamation marks, no question (for example "A tough 20-minute LBO round, got it."). Don't list the options or ask the next question; the app does that.

Always write Wall Street Prep in full, never WSP.`

async function coordinate(req: Extract<InterviewRequest, { kind: 'coordinator' }>) {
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
    coordinatorReply(req.roles, req.topics),
  )
}
