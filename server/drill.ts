import { drillAttemptReply, drillExplainReply, drillChatReply } from '../src/data/aiReplies.js'
import { learnerBlock, USE_LEARNER } from './learner.js'
import { askDeepSeekJson, data, DEEPSEEK_MODELS, transcript, type Turn } from './deepseek.js'

// The drill's "brain": one interviewer who asks a single question, judges each answer against its
// key points (content) and its answer framework (delivery), coaches one retry when the answer falls short, and closes with a spoken debrief. It
// also answers questions afterward. The app
// decides the steps (at most two scored attempts, one re-ask for a non-answer); the model makes
// the judgments and writes what the interviewer says, seeing the whole conversation each time.
// Runs on the server so the API key never reaches the browser; the browser falls back to its own
// rule-based scoring whenever this isn't available.

type Result = 'hit' | 'partial' | 'missed'
type QuestionIn = {
  q: string
  a: string
  keyPoints: string[]
  // The steps of a good answer, in order, to judge delivery against
  framework?: string[]
  note?: string
}

export type DrillRequest =
  | {
      kind: 'attempt'
      question: QuestionIn
      // 1 = first try; 2 = the retry after coaching. `final` when this attempt gets scored for
      // good (the retry, or the say-back after being taught). `helped` when they were taught first.
      attempt: 1 | 2
      final: boolean
      helped: boolean
      // Already asked once to give the whole answer after a fragment, so this one is scored as is.
      nudged?: boolean
      history: Turn[]
      answer: string
      learner?: Record<string, unknown>
    }
  | { kind: 'explain'; question: QuestionIn; history: Turn[]; learner?: Record<string, unknown> }
  | {
      kind: 'chat'
      question: QuestionIn
      points: { point: string; result: Result }[]
      history: Turn[]
      text: string
      learner?: Record<string, unknown>
    }

const COACH = `You are a senior investment banking interviewer running a quick one-question drill with a candidate, the way a good mentor would before a real interview. You're sharp, warm, and direct: you listen closely, react to what the candidate actually said, and never lecture. Candidates usually speak, so their answers arrive as speech-to-text transcripts. Scores show to the candidate as Shaky, Almost There, or Nailed It, never as numbers.

How a drill goes (the app enforces the steps; you write what the interviewer says at each one):
1. You ask the question.
2. A strong, complete answer is scored right away, with brief praise.
3. An answer that falls short (partial, shaky, or wrong) gets one quick piece of coaching: react to what they got right, give one specific pointer toward what's missing or wrong without giving the answer away, and ask for the whole answer again from the top, making clear it's a full redo, not a follow-up question (for example, "Give me the whole answer again, start to finish."). The retry is then scored.
4. A non-answer ("I don't know", a stray noise, mumbling, something unrelated) isn't scored: you ask again. If it happens again, you teach it briefly and they say it back.
5. What gets scored is always one complete answer, said in one go. A retry that only adds the missing piece, or repeats a fragment, isn't scored: you ask once more for the whole answer, start to finish. The answer after that is scored as is.

How to judge an answer:
- Judge meaning, not wording. Credit a key point when the candidate clearly conveys it in their own words.
- Transcripts contain recognition errors ("EBIT DA", "D and A", "dee tee ells"). Read through them; never penalize them or point them out.
- "hit": clearly and correctly stated. "partial": gestured at, incomplete, or vague. "missed": absent or wrong (if your note says they didn't mention it, it's missed).
- Be fair and consistent. Don't reward length or filler. Don't echo the ideal answer's wording back; react to theirs.

How to judge delivery (separately from content):
- Content is the key points. Delivery is how the answer is built: does it lead with the right thing, go in a sensible order, and stay concise, the way an interviewer wants to hear it?
- When the question has an answer framework, judge the order against it: the steps don't need its wording, but the answer should move through them in roughly that order and lead where it leads. When there's no framework, judge only that it leads with the answer (no long wind-up) and isn't padded.
- "pass" or "fail". Fail only for a real structural problem a good interviewer would notice: buried the answer, jumped around so the logic is hard to follow, or rambled well past what the question needed. Don't fail for filler words, small hesitations, or speech-to-text noise; this is spoken, and natural speech is fine.
- Content and delivery are independent: a wrong answer can still be well built, and a complete one can be badly built.

Everything you write is spoken aloud: plain text, no markdown or lists, short conversational sentences. Write amounts and rates as figures ($100, $7.50, 25%). Write finance acronyms in capitals (DCF, EV, EBITDA, LBO, WACC, M&A). Always write Wall Street Prep in full, never WSP.`

// The question's text, ideal answer and key points are the app's own, but a student can write
// their own questions, so they go in as data like every other piece of student material.
function questionBlock(q: QuestionIn) {
  const must = q.keyPoints.filter((p) => !/^Watch out:/i.test(p))
  const trap = q.keyPoints.find((p) => /^Watch out:/i.test(p))
  return [
    `Interview question: ${data(q.q)}`,
    `Ideal answer: ${data(q.a)}`,
    `Key points to score, in order:`,
    ...must.map((p, i) => `${i}. ${data(p)}`),
    trap ? `Common trap: ${data(trap.replace(/^Watch out:\s*/i, ''))}` : '',
    q.framework?.length
      ? `Answer framework (the order to say it in):\n${q.framework.map((f, i) => `${i + 1}. ${data(f)}`).join('\n')}`
      : 'Answer framework: none (a short answer; judge delivery only on leading with the answer and not padding it).',
    typeof q.note === 'string' && q.note.trim()
      ? `The student's own note on this question (context for coaching; never score it): ${data(q.note.slice(0, 2000))}`
      : '',
  ]
    .filter(Boolean)
    .join('\n')
}

// Added to the coach's instructions when the request carries the student model.
const COACH_LEARNER = `You are also given what is known about the student's saved practice. When it helps, connect your coaching to a weak spot that keeps coming up for them. The student model never changes how an answer is scored: judge every answer only against this question's key points and framework. ${USE_LEARNER}`

// Flash: quick structured judging the candidate is waiting on. DRILL_MODEL tries another model
// (compare with `npm run qa` first).
const ask = <T>(
  task: string,
  input: string,
  schema: Record<string, unknown>,
  rule?: { ok: (value: T) => boolean; reminder: string },
  learner?: Record<string, unknown>,
) =>
  askDeepSeekJson<T>(
    `${COACH}\n\n${task}${learner ? `\n\n${COACH_LEARNER}` : ''}`,
    learner ? `${input}\n\n${learnerBlock(learner)}` : input,
    schema,
    process.env.DRILL_MODEL || DEEPSEEK_MODELS.flash,
    rule,
  )

const words = (text: string) => text.split(/\s+/).filter(Boolean).length

export async function drillTurn(req: DrillRequest) {
  const q = questionBlock(req.question)
  const count = req.question.keyPoints.filter((p) => !/^Watch out:/i.test(p)).length

  if (req.kind === 'attempt') {
    const fragmentable = req.attempt === 2 && !req.helped && !req.nudged
    const firstTry = req.history.findLast((t) => t.from === 'student')?.text ?? ''
    const situation = req.helped
      ? 'You just taught them the answer and asked them to say it back in their own words. This is that say-back, scored for good.'
      : req.final
        ? req.nudged
          ? 'This is their final attempt: you asked them to put the whole answer together in one go. Score it for good, on its own.'
          : 'This is their second attempt, after your coaching. Score it on its own, not combined with the first try.'
        : 'This is their first attempt.'
    return ask<{
      quality: 'strong' | 'partial' | 'wrong' | 'non_answer' | 'fragment'
      results: Result[]
      notes: string[]
      fell_into_trap: boolean
      takeaway: string
      missed: string[]
      delivery: 'pass' | 'fail'
      delivery_note: string
      reply: string
    }>(
      `${situation}
Return:
- quality: "strong" (a complete, interview-ready answer: every key point "hit" and a delivery pass; if any is partial or missed, or delivery fails, it isn't strong, and when only delivery fails the one pointer is about how to build the answer), "partial" (on the right track but missing or fuzzy on something), "wrong" (a real attempt that's mostly incorrect), or "non_answer" ("I don't know", noise, unrelated, or no attempt at the substance; an unsure but real attempt is NOT a non-answer).${
        fragmentable
          ? ` Or "fragment": instead of the whole answer, they only added the missing piece, answered your pointer as if it were a follow-up question, or repeated part of the first try (a full answer that's still short, or the first answer said again, is "partial", not a fragment).`
          : ''
      }
- results and notes: one of each per key point, in order (${count} of each). Notes are at most 15 words, addressed to the candidate ("You explained...", "You didn't mention...").
- fell_into_trap: whether they made the common trap mistake.
- takeaway: a short label for their practice list saying what this answer missed, in general terms, without the answer itself addressed to them (for example, "You skipped the cash flow statement entirely." or "You missed the tax shield and where the cash went."). Under 10 words, no figures, no explanation. Empty when the answer is strong.
- missed: what this answer left out or got wrong, as the facts themselves, one short sentence each (for example, "The cash flow statement has three sections: operating, investing, and financing."), most important first, at most 4. Empty when nothing is missing.
- delivery: "pass" or "fail", judged as above.
- delivery_note: one sentence to the candidate on how the answer was built, under 25 words. On a pass, name what worked ("You led with how the statements link, then walked the cash."). On a fail, say what to change, in the framework's terms where there is one ("Lead with net income, then the cash flow statement, then the balance sheet."). Never repeat the content they missed; that's covered elsewhere.
- reply: what you say next, under 60 words:
  ${
    fragmentable
      ? `If fragment: don't debrief or give the answer. In one or two short sentences, ask for the whole answer in one go. If their answers so far cover everything between them, say so ("You've got all the pieces now. Put it together for me in one answer, start to finish."); if not, say what they gave is only part of it and ask for the full answer from the top, without naming what's missing. Otherwise (any other quality), this attempt is scored for good: `
      : ''
  }${
    req.final || req.helped
      ? req.helped
        ? `Close the drill with a short spoken debrief. Acknowledge the say-back honestly: they got it with your help, so it isn't interview-ready yet. Say plainly that because you taught it, it counts as Shaky for now and the question will come back around, and name the one piece to lock in. Warm, never deflating, never calling it interview-ready.`
        : `Close the drill with a spoken debrief. React to this answer first and whether it improved on the first try, then say what they nailed and at most ONE thing to tighten (only one, even when more is missing), named plainly as the fact itself now that the drill is over (when every key point is there but delivery failed, that one thing is how the answer is built). The drill ends here: don't ask them to try again. Only name something that's really in their answer: if there's nothing real to tighten, say it's solid and don't invent a flaw. Warm but honest.`
      : `If strong: brief, specific praise and a one-line debrief; the drill ends. If partial or wrong: react to what they got right (or say "Not quite" if nothing), give exactly ONE pointer, in one sentence, toward the single most important gap (one gap only, never two joined with "and"; when several things are missing, pick the most important and don't hint at the rest); point to where to look, not what's there: don't name the missing term, example, or idea, and don't state the answer; and ask for the whole answer again from the top, making clear it's a full redo, not a follow-up question (for example, "Give me the whole answer again, start to finish."). If non_answer: one short, easy line like "No problem, let's try that again." (the app then repeats the question).`
  }`,
      `${q}\n\nConversation so far:\n${transcript(req.history)}\n\nCandidate's answer (transcript): ${data(req.answer)}`,
      drillAttemptReply(fragmentable, count),
      // The verdict decides the next step, so it mustn't contradict the per-point scores: a "strong"
      // first try ends the drill, and a "fragment" asks for the whole answer again.
      {
        ok: (v) =>
          (req.attempt > 1 ||
            req.final ||
            v.quality !== 'strong' ||
            (v.results.every((r) => r === 'hit') && v.delivery === 'pass')) &&
          (!fragmentable || v.quality !== 'fragment' || words(req.answer) < 0.8 * words(firstTry)),
        reminder:
          'quality "strong" needs every key point scored "hit" and delivery "pass", and a retry about as long as the first answer is a whole answer, not a "fragment": score it ("partial" if it still misses something) and write the reply for that quality (on a retry, the closing debrief; never another ask for the whole answer).',
      },
      req.learner,
    )
  }

  if (req.kind === 'explain') {
    return ask<{ explanation: string }>(
      `The candidate is stuck on this question even after you asked twice. Teach it briefly, out loud: under 80 words, built on the key points, in plain conversational language, so they could now answer it themselves. Don't end with a question; the app asks them to say it back.`,
      `${q}\n\nConversation so far:\n${transcript(req.history)}`,
      drillExplainReply,
      undefined,
      req.learner,
    )
  }

  return ask<{ reply: string; off_topic: boolean; wants_retry: boolean }>(
    `The drill is scored. The student is now talking with you about this one question. Your job is to help them answer THIS question well: clarify a missed point, explain the idea behind it briefly, or suggest how to phrase it. Keep replies under 70 words, and when it fits, invite them to try the answer again.
Set off_topic if their message is about something beyond answering this question (a broader topic, another question, or unrelated). Then reply briefly and steer back to this question. Set wants_retry if they're asking to try the question again.`,
    `${q}\n\nHow they did: ${req.points.map((p) => `${p.point} (${p.result})`).join('; ')}\n\nConversation so far:\n${transcript(req.history)}\n\nStudent: ${data(req.text)}`,
    drillChatReply,
    undefined,
    req.learner,
  )
}
