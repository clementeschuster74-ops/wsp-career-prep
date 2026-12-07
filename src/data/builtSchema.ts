// The session builder's contract (docs/ai-session-builder.md), as the server accepts and returns
// it. Plain functions only, so the browser and the server both run it: the server throws away a
// model reply that fails, and the browser checks the reply again before saving anything.
import { checkLearner } from './learnerSchema.js'

export type BuildRequest = {
  kind: 'build'
  topic: string
  role: string
  learner?: Record<string, unknown>
}
export type BuiltQuestion = {
  q: string
  a: string
  keyPoints: string[]
  difficulty: 'easy' | 'medium' | 'hard'
}
export type BuiltConcept = { title: string; goal: string; question: BuiltQuestion }
export type BuiltReply =
  | { scope: 'off_topic' }
  | { scope: 'finance'; title: string; intro: string; concepts: BuiltConcept[] }

// What a built session may hold. A question's wording, answer and key points fit the limits of a
// student's own question (LIMITS in data/progress), which is how they are saved.
export const BUILT = {
  topic: 200,
  title: 60,
  intro: 400,
  concepts: [4, 6],
  conceptTitle: 80,
  goal: 300,
  q: 500,
  a: 1500,
  keyPoints: [3, 5],
  point: 200,
} as const

const oneLine = (x: unknown, max: number) =>
  typeof x === 'string' && !/[\p{Cc}\p{Zl}\p{Zp}]/u.test(x) && x.trim() && x.trim().length <= max
    ? x.trim()
    : null

// The request as sent, or null: a one-line topic and role, and optionally the student model.
// Nothing else is accepted, so no question text can ride along.
export function checkBuild(x: unknown): BuildRequest | null {
  if (!x || typeof x !== 'object' || Array.isArray(x)) return null
  const r = x as Record<string, unknown>
  if (Object.keys(r).some((k) => !['kind', 'topic', 'role', 'learner'].includes(k))) return null
  const topic = oneLine(r.topic, BUILT.topic)
  const role = oneLine(r.role, 60)
  if (r.kind !== 'build' || !topic || !role) return null
  if (!('learner' in r)) return { kind: 'build', topic, role }
  const learner = checkLearner(r.learner)
  return learner && { kind: 'build', topic, role, learner }
}

const text = (x: unknown, max: number) =>
  typeof x === 'string' && x.trim() && x.trim().length <= max ? x.trim() : null
// Markdown, the abbreviation the app never shows, and a score as a number: none belong in a session.
const UNWANTED = /\*\*|`|^\s*#{1,6}\s|^\s*[-*•]\s|\bWSP\b|\b\d+(?:\.\d+)?\s*\/\s*10\b/m
const same = (s: string) =>
  s
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, ' ')
    .trim()
const between = (n: number, [min, max]: readonly [number, number]) => n >= min && n <= max

// A model's reply as a session, trimmed, or null when it breaks a rule: the shape and lengths
// above, 4 to 6 concepts each with one question of at least six words and 3 to 5 key points, no
// two concept titles or questions alike, and plain text throughout.
export function checkBuilt(x: unknown): BuiltReply | null {
  const r = (x ?? {}) as Record<string, unknown>
  if (r.scope === 'off_topic') return { scope: 'off_topic' }
  const title = oneLine(r.title, BUILT.title)
  const intro = text(r.intro, BUILT.intro)
  if (r.scope !== 'finance' || !title || !intro || !Array.isArray(r.concepts)) return null
  if (!between(r.concepts.length, BUILT.concepts)) return null
  const concepts: BuiltConcept[] = []
  for (const raw of r.concepts as Record<string, unknown>[]) {
    const question = (raw?.question ?? {}) as Record<string, unknown>
    const conceptTitle = oneLine(raw?.title, BUILT.conceptTitle)
    const goal = text(raw?.goal, BUILT.goal)
    const q = text(question.q, BUILT.q)
    const a = text(question.a, BUILT.a)
    const points = Array.isArray(question.keyPoints) ? question.keyPoints : []
    const keyPoints = points.map((p) => text(p, BUILT.point))
    const difficulty = (['easy', 'medium', 'hard'] as const).find((d) => d === question.difficulty)
    if (!conceptTitle || !goal || !q || !a || !difficulty) return null
    if (!between(keyPoints.length, BUILT.keyPoints) || keyPoints.includes(null)) return null
    if (same(q).split(' ').length < 6) return null
    concepts.push({
      title: conceptTitle,
      goal,
      question: { q, a, keyPoints: keyPoints as string[], difficulty },
    })
  }
  const all = [
    title,
    intro,
    ...concepts.flatMap((c) => [
      c.title,
      c.goal,
      c.question.q,
      c.question.a,
      ...c.question.keyPoints,
    ]),
  ]
  if (all.some((s) => UNWANTED.test(s))) return null
  for (const of of [concepts.map((c) => same(c.title)), concepts.map((c) => same(c.question.q))])
    if (new Set(of).size !== of.length) return null
  return { scope: 'finance', title, intro, concepts }
}
