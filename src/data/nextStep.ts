import { ownerFetch } from '@/lib/ownerFetch'
import { useEffect, useState } from 'react'
import type { QuestionInfo as Question } from './questionIndex'
import type { TopicGrade } from './readiness'
import { questionsUrl, type QuestionView } from '@/lib/routes'

// Home's recommended next step: the steps the student can take now (the unfinished items of the
// path stage they're on, data/path), the first being the rules' pick. When the server has a key,
// DeepSeek picks one of them from the student model (data/learner, server/nextStep.ts) and says why.

export const ALL: QuestionView = {
  topic: null,
  q: '',
  yours: false,
  tiers: [],
  difficulties: [],
  scores: [],
  tags: [],
  starred: false,
  concept: null,
  page: 1,
}

export type Action = { label: string; to: string; reason?: string }
export type Step = { id: string; title: string; detail: string; action: Action }

// A topic's next step. By topic opens the Question Bank filtered to those questions; the next step
// (coach) opens the first of them with the Coach drilling it.
export function topicAction(t: TopicGrade, coach = false): Action | null {
  const g = t.toGoal
  if (t.done) return null
  const drill = (
    label: string,
    reason: string,
    questions: Question[],
    patch: Partial<QuestionView>,
  ) => {
    const first =
      coach &&
      [...questions].sort((a, b) =>
        a.number.localeCompare(b.number, undefined, { numeric: true }),
      )[0]
    const view: QuestionView = { ...ALL, tiers: ['always', 'usually'], topic: t.topic, ...patch }
    return {
      label,
      reason,
      to: first ? questionsUrl(view, first.number, true) : questionsUrl(view),
    }
  }
  const questions = (n: number) => (n === 1 ? 'question' : 'questions')
  // Steps 1 and 2 need no Frequency filter: the topic on Your list is its always- and often-asked
  // questions.
  // 1. Practice the always- and often-asked questions not done yet.
  if (g.more > 0)
    return drill(
      'Practice',
      `${g.more} always- or often-asked ${questions(g.more)} left to practice.`,
      t.untested,
      { scores: ['none'] },
    )
  // 2. Raise the average, Shaky first. With nothing Shaky or Almost There left, every practiced
  // question is Nailed It, so the average is already at the goal.
  if (g.needsStrength) {
    if (t.low.length)
      return drill(
        `Redo ${t.low.length} Shaky`,
        `${t.low.length} ${questions(t.low.length)} still Shaky. Redo them to raise your average.`,
        t.low,
        { scores: ['shaky'] },
      )
    if (t.mid.length)
      return drill(
        `Redo ${t.mid.length} Almost There`,
        `${t.mid.length} ${questions(t.mid.length)} Almost There. Redo them to nail them.`,
        t.mid,
        { scores: ['almost'] },
      )
  }
  return null
}

const DAY = 86_400_000

// The AI's pick for these steps and facts, kept in this browser under a hash of the request: reused
// for a day while it stays the same (ten minutes when the AI wasn't available), asked again once it
// changes. No pick (null) means the rule-based step.
const CACHE = 'next-step-ai'
type Pick = { id: string; reason: string } | null
export const requestBody = (steps: Step[], learner: object) =>
  JSON.stringify({
    candidates: steps.map(({ id, title, detail }) => ({ id, title, detail })),
    learner,
  })
const hash = (s: string) =>
  [...s].reduce((h, c) => Math.imul(h ^ c.charCodeAt(0), 16777619) >>> 0, 2166136261).toString(36)

// What the cache is keyed on: the steps and the learner's standing, not the log of what they just did
// (`recent`) or today's date, which change with every drill and would ask the AI again each time.
const keyOf = (body: string) => {
  const { candidates, learner } = JSON.parse(body) as { candidates: unknown; learner: object }
  const { recent, today, ...standing } = learner as Record<string, unknown>
  void recent
  void today
  return hash(JSON.stringify({ candidates, learner: standing }))
}

function cachedPick(body: string, cache = CACHE): { pick: Pick } | null {
  try {
    const c = JSON.parse(localStorage.getItem(cache) ?? 'null') as {
      key: string
      at: number
      pick: Pick
    } | null
    if (!c || c.key !== keyOf(body) || !Number.isFinite(c.at) || c.at < 0 || c.at > Date.now())
      return null
    const offered: unknown = JSON.parse(body).candidates
    const valid =
      c.pick === null ||
      (typeof c.pick?.id === 'string' &&
        typeof c.pick.reason === 'string' &&
        c.pick.reason.trim().length > 0 &&
        c.pick.reason.length <= 300 &&
        Array.isArray(offered) &&
        offered.some((item) => item?.id === c.pick!.id))
    return valid && Date.now() - c.at < (c.pick ? DAY : 600_000) ? c : null
  } catch {
    return null
  }
}

// Asks the server (a requestBody), keeping a reply only if it names one of the steps offered, with
// a reason. Each list the AI picks from keeps its own cache.
export async function askNextStep(body: string, cache = CACHE): Promise<Pick> {
  const hit = cachedPick(body, cache)
  if (hit) return hit.pick
  let pick: Pick = null
  let answered = false
  try {
    const res = await ownerFetch('/api/plan/next', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body,
      signal: AbortSignal.timeout(30_000),
    })
    const reply = res.ok ? ((await res.json()) as { id?: unknown; reason?: unknown }) : null
    answered = reply !== null
    const reason = typeof reply?.reason === 'string' ? reply.reason.trim().slice(0, 300) : ''
    const offered = (JSON.parse(body) as { candidates: { id: string }[] }).candidates
    if (reason && offered.some((c) => c.id === reply?.id))
      pick = { id: reply!.id as string, reason }
  } catch {
    // No server, no key, offline or too slow: the rule-based step stays.
  }
  // Only an answer is remembered (even one with no valid pick); a failure is asked again next time
  if (!answered) return pick
  try {
    localStorage.setItem(cache, JSON.stringify({ key: keyOf(body), at: Date.now(), pick }))
  } catch {
    // Storage can be blocked; it's asked again next time.
  }
  return pick
}

// The step to show: the AI's pick with its reason (at once when it's cached), else the rule-based
// one, which also shows while the AI is asked. Asked a second after the request settles (the weak
// spots load on demand), not on every render.
export function useRecommendedStep(
  steps: Step[],
  learner: object,
  // A second list (Home's resume row) names its own cache
  list?: string,
): Step & { reason?: string } {
  const cache = list ? `${CACHE}:${list}` : CACHE
  const body = requestBody(steps, learner)
  const [asked, setAsked] = useState<{ body: string; pick: Pick } | null>(null)
  useEffect(() => {
    if (cachedPick(body, cache)) return
    let live = true
    const timer = setTimeout(
      () => void askNextStep(body, cache).then((pick) => live && setAsked({ body, pick })),
      1000,
    )
    return () => {
      live = false
      clearTimeout(timer)
    }
  }, [body, cache])
  const pick = asked?.body === body ? asked.pick : cachedPick(body, cache)?.pick
  const chosen = pick && steps.find((s) => s.id === pick.id)
  return chosen ? { ...chosen, reason: pick.reason } : steps[0]
}
