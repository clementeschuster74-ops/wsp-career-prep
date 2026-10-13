import { chaptersFor, type Chapter, type Role } from './curriculum'
import { conceptsOf } from './focus'
import type { ListTier } from './questionMeta'
import { TOPIC_QUESTIONS, type QuestionInfo as Question } from './questionIndex'
import { syllabusFor } from './syllabus'
import type { Depth } from '@/lib/role'
import files from 'virtual:wsp-data/tiers'

// What matters for a role, in one place (docs/DATA_ARCHITECTURE.md). Every question is rated per
// role by how often it's asked: always, usually, sometimes or never (./askTiers, one file per topic
// keyed by question number, each with its reason). The role's list, which screens show first, is
// its always- and usually-asked questions; at Comprehensive depth the sometimes-asked ones join
// them. Never-asked questions are on no list. The student picks the depth with the role (lib/role).

export type AskTier = ListTier | 'never'
// How a list shows a question at a depth: its tier, or other when it's off the list.
export type Tier = ListTier | 'other'

const BY_NUMBER: Record<string, { tiers: Record<Role, AskTier> }> = Object.assign(
  {},
  ...Object.values(files),
)

// A question's rating for the role. The student's own questions aren't rated.
export const askTierOf = (role: Role, x: Question): AskTier =>
  BY_NUMBER[x.number]?.tiers[role] ?? 'never'

export function tierOf(role: Role, depth: Depth, x: Question): Tier {
  const t = askTierOf(role, x)
  return t === 'never' || (t === 'sometimes' && depth === 'focused') ? 'other' : t
}

export const TIER_RANK: Record<Tier, number> = { always: 0, usually: 1, sometimes: 2, other: 3 }

// A topic's questions for the role: always, usually, (sometimes,) then the rest, each by number.
export const topicQuestionsFor = (role: Role, depth: Depth, topic: Chapter) =>
  [...TOPIC_QUESTIONS[topic]].sort(
    (x, y) => TIER_RANK[tierOf(role, depth, x)] - TIER_RANK[tierOf(role, depth, y)],
  )

export type ListTopic<T extends Question = Question> = {
  topic: Chapter
  always: T[]
  usually: T[]
  // Empty at Focused depth.
  sometimes: T[]
}

// Your list: each topic with questions on it, in order of how much the topic matters for the role.
export function yourList(role: Role, depth: Depth): ListTopic[] {
  return chaptersFor(role)
    .map((topic) => {
      const of = (t: Tier) => TOPIC_QUESTIONS[topic].filter((x) => tierOf(role, depth, x) === t)
      return { topic, always: of('always'), usually: of('usually'), sometimes: of('sometimes') }
    })
    .filter((t) => listQuestions(t).length > 0)
}

// A list topic's questions in the order they're shown.
export const listQuestions = <T extends Question>(t: ListTopic<T>) => [
  ...t.always,
  ...t.usually,
  ...t.sometimes,
]

// The list in the order it's shown, for stepping through it question by question.
export const yourListFlat = (role: Role, depth: Depth) =>
  yourList(role, depth).flatMap(listQuestions)

// Concepts take their tier from the questions: a concept is always-asked for the role if an
// always-asked question tests it (in one of its scored key points), otherwise usually-asked if a
// usually-asked one does. Concepts no list question tests are left out.
export function conceptTiers(role: Role) {
  const out = new Map<string, 'always' | 'usually'>()
  for (const x of yourListFlat(role, 'focused')) {
    const tier = tierOf(role, 'focused', x) as 'always' | 'usually'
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
