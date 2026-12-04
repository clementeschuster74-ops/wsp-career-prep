import { chaptersFor, type Chapter, type Role } from './curriculum'
import { conceptsOf } from './focus'
import type { ListTier } from './questionMeta'
import { QUESTION_INFO, TOPIC_QUESTIONS, type QuestionEntry as Question } from './questionIndex'
import { syllabusFor } from './syllabus'
import ratings from 'virtual:wsp-data/tiers'

// What matters for a role, in one place (docs/CURRENT_STATE.md). Every question is rated per
// role by how often it's asked: always, usually, sometimes or never (./askTiers, one file per topic
// keyed by question number, each with its reason). The role's list, which screens show first and
// which readiness and the plan count, is its always- and usually-asked questions. Sometimes-asked
// ones are extra practice, never part of the list; never-asked ones are on no list.

export type AskTier = ListTier | 'never'
// A question's tier for the role, or other when it's never asked or isn't rated.
export type Tier = ListTier | 'other'

// Each question's ratings as they're stored: a letter per role, in the roles' order.
const LETTERS = new Map(
  Object.entries(QUESTION_INFO).flatMap(([section, questions]) =>
    questions.map((x, i) => [x.number, ratings.tiers[section][i]] as const),
  ),
)
const COLUMN = new Map(ratings.roles.map((role, i) => [role, i]))
const RATING: Record<string, AskTier> = { a: 'always', u: 'usually', s: 'sometimes', n: 'never' }

// A question's rating for the role. The student's own questions aren't rated.
export const askTierOf = (role: Role, x: Question): AskTier =>
  RATING[LETTERS.get(x.number)?.[COLUMN.get(role) ?? -1] ?? ''] ?? 'never'

export function tierOf(role: Role, x: Question): Tier {
  const t = askTierOf(role, x)
  return t === 'never' ? 'other' : t
}

// Whether the question is in the role's prep: always or usually asked.
export const inPrep = (role: Role, x: Question) => {
  const t = tierOf(role, x)
  return t === 'always' || t === 'usually'
}

export const TIER_RANK: Record<Tier, number> = { always: 0, usually: 1, sometimes: 2, other: 3 }

// A topic's questions for the role: always, usually, sometimes, then the rest, each by number.
export const topicQuestionsFor = (role: Role, topic: Chapter) =>
  [...TOPIC_QUESTIONS[topic]].sort(
    (x, y) => TIER_RANK[tierOf(role, x)] - TIER_RANK[tierOf(role, y)],
  )

export type ListTopic<T extends Question = Question> = {
  topic: Chapter
  always: T[]
  usually: T[]
}

// Your list: each topic with questions on it, in order of how much the topic matters for the role.
export function yourList(role: Role): ListTopic[] {
  return chaptersFor(role)
    .map((topic) => {
      const of = (t: Tier) => TOPIC_QUESTIONS[topic].filter((x) => tierOf(role, x) === t)
      return { topic, always: of('always'), usually: of('usually') }
    })
    .filter((t) => listQuestions(t).length > 0)
}

// A list topic's questions in the order they're shown.
export const listQuestions = <T extends Question>(t: ListTopic<T>) => [...t.always, ...t.usually]

// The list in the order it's shown, for stepping through it question by question.
export const yourListFlat = (role: Role) => yourList(role).flatMap(listQuestions)

// Concepts take their tier from the questions: a concept is always-asked for the role if an
// always-asked question tests it (in one of its scored key points), otherwise usually-asked if a
// usually-asked one does. Concepts no list question tests are left out.
export function conceptTiers(role: Role) {
  const out = new Map<string, 'always' | 'usually'>()
  for (const x of yourListFlat(role)) {
    const tier = tierOf(role, x) as 'always' | 'usually'
    for (const id of conceptsOf(x)) if (tier === 'always' || !out.has(id)) out.set(id, tier)
  }
  return out
}

// How much of the role's list each study session teaches: of the concepts in its syllabus, how
// many are always- and usually-asked for the role, and how many there are in all. Sessions that
// teach none of the list are left out.
export function sessionCoverage(role: Role) {
  const tiers = conceptTiers(role)
  const out = new Map<string, { always: number; usually: number; total: number }>()
  for (const lesson of new Set(
    Object.values(TOPIC_QUESTIONS)
      .flat()
      .flatMap((x) => x.lessons ?? [x.lesson]),
  )) {
    const items = syllabusFor(lesson)
    const always = items.filter((i) => tiers.get(i.id) === 'always').length
    const usually = items.filter((i) => tiers.get(i.id) === 'usually').length
    if (always + usually) out.set(lesson, { always, usually, total: items.length })
  }
  return out
}
