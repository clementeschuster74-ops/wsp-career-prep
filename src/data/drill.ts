import type { Question } from './questionMeta'
import { normalize } from '@/lib/utils'

// Scoring for a one-question drill. The AI scores it (scoreFromAI) against the key points as its
// rubric; when it can't be reached, this checks the student's answer against each key point by the
// point's important words.

export type PointResult = 'hit' | 'partial' | 'missed'
export type Verdict = 'ready' | 'almost' | 'needs-work'

// A drill's score out of 10, from its key points: full credit for a hit, half for a partial.
// Needing to be taught caps it at 4, since the answer wasn't theirs. Delivery (how the answer was
// built, judged against its framework) only matters at the top: every point with a delivery fail
// is 9, Almost There, so Nailed It takes both. Drills from before delivery was judged, and rule-
// scored ones, have none and keep their score. A hint caps it at 9 too: they got there with a nudge.
export type Delivery = 'pass' | 'fail'
export function outOf10(
  points: PointResult[],
  helped = false,
  delivery?: Delivery,
  hinted = false,
) {
  const credit = points.reduce((n, p) => n + (p === 'hit' ? 1 : p === 'partial' ? 0.5 : 0), 0)
  const score = points.length ? Math.round((credit / points.length) * 10) : 10
  if (helped) return Math.min(score, 4)
  return delivery === 'fail' || hinted ? Math.min(score, 9) : score
}

const WATCH_OUT = /^Watch out:\s*/i
export const isWatchOut = (point: string) => WATCH_OUT.test(point)

// Words that carry no meaning on their own, so they never count toward a match.
const STOP = new Set(
  (
    'the a an and or but of to in on at for from by with as is are was were be been it its this ' +
    'that these those you your their they them what which who how why when than then so if not ' +
    "no don't do does can could would should will just only also more most less very into out " +
    'about over under per each any all both some such like vs via'
  ).split(' '),
)

const words = (text: string) =>
  normalize(text)
    .replace(/[^a-z0-9%$&/ -]/g, ' ')
    .split(/[\s/-]+/)
    .filter((w) => w.length > 2 && !STOP.has(w))

// The words a key point expects the answer to contain (the trap prefix doesn't count).
export const keywordsOf = (point: string) => [...new Set(words(point.replace(WATCH_OUT, '')))]

export function scorePoint(point: string, answer: string): PointResult {
  const want = keywordsOf(point)
  if (want.length === 0) return 'hit'
  const have = new Set(words(answer))
  const share = want.filter((w) => have.has(w)).length / want.length
  return share >= 0.5 ? 'hit' : share >= 0.25 ? 'partial' : 'missed'
}

export type DrillScore = {
  // One per must-say point, in order; "Watch out" points are reminders, not scored. `note` is the
  // AI's one-line comment on the point, when AI scored it.
  points: { point: string; result: PointResult; note?: string }[]
  watchOut?: string
  // Whether the AI flagged the student falling into the trap.
  trapped?: boolean
  verdict: Verdict
  // Scored by AI, or by the local rules (which match key terms).
  by: 'ai' | 'rules'
  // They were stuck and got the explanation before answering, so the score is capped at 4.
  helped?: boolean
  // They took a hint before answering, so the score is capped at 9 (Almost There).
  hinted?: boolean
  // The first attempt's score out of 10, when this is the retry after coaching.
  first?: number
  // What the answer left out or got wrong, a short sentence each (from the AI).
  missed?: string[]
  // What the answer missed, in a sentence, for Focus Areas (from the AI).
  takeaway?: string
  // How the answer was built against its framework, with the AI's one line on it.
  delivery?: { result: Delivery; note: string }
}

export function scoreAnswer(question: Pick<Question, 'keyPoints'>, answer: string): DrillScore {
  const all = question.keyPoints ?? []
  const points = all
    .filter((p) => !isWatchOut(p))
    .map((point) => ({ point, result: scorePoint(point, answer) }))
  return { points, watchOut: all.find(isWatchOut), verdict: verdictOf(points), by: 'rules' }
}

// The same score shape from the AI's per-point results (ignoring any it got the count of wrong).
export function scoreFromAI(
  question: Pick<Question, 'keyPoints'>,
  ai: {
    results: PointResult[]
    notes: string[]
    fell_into_trap: boolean
    takeaway?: string
    missed?: string[]
    delivery?: Delivery
    delivery_note?: string
  },
): DrillScore | null {
  const all = question.keyPoints ?? []
  const must = all.filter((p) => !isWatchOut(p))
  if (ai.results.length !== must.length) return null
  const points = must.map((point, i) => ({ point, result: ai.results[i], note: ai.notes[i] }))
  return {
    points,
    watchOut: all.find(isWatchOut),
    trapped: ai.fell_into_trap,
    // Full marks on content but built badly isn't ready yet
    verdict: ai.delivery === 'fail' && verdictOf(points) === 'ready' ? 'almost' : verdictOf(points),
    by: 'ai',
    ...(ai.takeaway ? { takeaway: ai.takeaway } : {}),
    ...(ai.missed?.length ? { missed: ai.missed } : {}),
    ...(ai.delivery ? { delivery: { result: ai.delivery, note: ai.delivery_note ?? '' } } : {}),
  }
}

export function verdictOf(points: { result: PointResult }[]): Verdict {
  if (points.length === 0) return 'ready'
  const credit = points.reduce(
    (n, p) => n + (p.result === 'hit' ? 1 : p.result === 'partial' ? 0.5 : 0),
    0,
  )
  const share = credit / points.length
  return share >= 0.85 ? 'ready' : share >= 0.5 ? 'almost' : 'needs-work'
}

export type Quality = 'strong' | 'partial' | 'wrong' | 'non_answer'

// The rule-based stand-in for the AI's read on an answer.
export const qualityOf = (score: DrillScore, text: string): Quality =>
  isStuck(text) ? 'non_answer' : score.verdict === 'ready' ? 'strong' : 'partial'

export const RETRY_COACHING =
  'Good start, but there’s more to it. Think about what else changes, then give me the whole answer again, start to finish.'

// When a retry only adds a piece instead of the whole answer: what gets scored is one complete
// answer, so ask for it once more.
export const WHOLE_ANSWER =
  'That’s part of it. Now put it all together for me in one answer, start to finish.'

// After the result, the student can keep talking about this question. Replies stay on answering
// it well; a couple of turns that wander off it earn an offer to continue as a study session.

// How much of what the student said is about this question (its wording, key points, answer).
export function relevance(question: Question, text: string) {
  const said = [...new Set(words(text))]
  if (said.length === 0) return 1
  const vocab = new Set(
    words(`${question.q} ${question.a} ${(question.keyPoints ?? []).join(' ')}`),
  )
  return said.filter((w) => vocab.has(w)).length / said.length
}

export const wantsRetry = (text: string) => /\b(again|retry|redo|one more|another go)\b/i.test(text)

export type CoachTurn =
  | { kind: 'explain'; text: string }
  | { kind: 'redirect'; text: string }
  | { kind: 'handoff'; text: string }

// On topic: the key point closest to what they asked, backed by the ideal answer's matching
// sentence. Off topic once: a nudge back. Off topic again: the study-session offer.
export function coachTurn(
  question: Question,
  score: DrillScore,
  text: string,
  drift: number,
): CoachTurn {
  if (relevance(question, text) >= 0.34) {
    const asked = new Set(words(text))
    const overlap = (s: string) => keywordsOf(s).filter((w) => asked.has(w)).length
    const best = [...score.points].sort(
      (a, b) =>
        overlap(b.point) - overlap(a.point) ||
        Number(b.result !== 'hit') - Number(a.result !== 'hit'),
    )[0]
    const sentences = question.a.split(/(?<=[.!?])\s+/)
    const support = best
      ? [...sentences].sort((a, b) => overlap(b + best.point) - overlap(a + best.point))[0]
      : sentences[0]
    return {
      kind: 'explain',
      text: best
        ? `The piece to land here: ${best.point.replace(/\.$/, '')}. ${support} Want to try the full answer again?`
        : `${support} Want to try the full answer again?`,
    }
  }
  return drift >= 1
    ? {
        kind: 'handoff',
        text: "We're getting past this one question. I'm here to help you answer it well, but a study session is the place to dig into the bigger topic.",
      }
    : {
        kind: 'redirect',
        text: "Let's keep this to answering the question well. Is there a part of the answer you'd like to work on?",
      }
}

// A non-answer: "I don't know", "no idea", "pass". The AI decides when it's set up; this is the
// rule-based stand-in, for short replies only (a longer reply is an attempt, even if unsure).
export const isStuck = (text: string) =>
  text.trim().split(/\s+/).length <= 8 &&
  /\b(i\s*(really\s*)?(don'?t|do not|dunno)\s*know|idk|no idea|not sure|no clue|pass|skip|i'?m stuck|stuck)\b/i.test(
    text,
  )

// The rule-based explanation: the key points, said plainly.
export const explainFromKeyPoints = (question: Question) =>
  (question.keyPoints ?? [])
    .filter((p) => !isWatchOut(p))
    .map((p) => p.replace(/\.$/, ''))
    .join('. ') + '.'

// After being helped, the result counts as needing work (capped at 4/10) however the say-back scores.
export const markHelped = (score: DrillScore): DrillScore => ({
  ...score,
  helped: true,
  verdict: 'needs-work',
})

// After a hint, the best it can be is Almost There, however the answer scores.
export const markHinted = (score: DrillScore): DrillScore => ({
  ...score,
  hinted: true,
  verdict: score.verdict === 'ready' ? 'almost' : score.verdict,
})

// Hints, in order, built only from the question's own content (no AI): how many steps the answer
// has and the first of them (from its framework), then the next. A question without a framework
// uses its first two key points. After those, there are no more.
export function hintsFor(question: Pick<Question, 'framework' | 'keyPoints'>): string[] {
  const bare = (t: string) => t.trim().replace(/\.+$/, '')
  const steps = (question.framework ?? []).map(bare)
  if (steps.length >= 2)
    return [
      `Build it in ${steps.length} steps. Start with: ${steps[0]}.`,
      `Next step: ${steps[1]}.`,
    ]
  const points = (question.keyPoints ?? []).filter((p) => !isWatchOut(p)).map(bare)
  return [
    ...(points[0] ? [`Make sure you cover this: ${points[0]}.`] : []),
    ...(points[1] ? [`And this: ${points[1]}.`] : []),
  ]
}
export const NO_MORE_HINTS = 'That’s all the hints for this one. Show the answer if you’re stuck.'

// Asking for a hint in words, typed or said ("hint", "can I get a hint?")
export const wantsHint = (text: string) =>
  /^\s*(a )?(hint|(can|could|may) i (get|have) a hint|give me a hint|any hints?)( please)?\W*$/i.test(
    text,
  )

// Which wording to ask this time: any of the main question and its variants, at random. It never
// repeats the wording asked last (`avoid`, or the most recent in `asked`), so a retry or the next
// drill always sounds different. `asked` is oldest first, most recent last.
export function pickWording(
  question: Pick<Question, 'q' | 'variants'>,
  asked: string[] = [],
  avoid?: string,
) {
  const all = [question.q, ...(question.variants ?? [])]
  const last = avoid ?? asked[asked.length - 1]
  const pool = all.length > 1 ? all.filter((w) => w !== last) : all
  return pool[Math.floor(Math.random() * pool.length)]
}
