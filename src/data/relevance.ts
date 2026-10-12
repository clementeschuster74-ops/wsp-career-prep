import { chaptersFor, type Chapter, type Role } from './curriculum'
import { conceptsOf } from './focus'
import type { ListTier } from './questionMeta'
import { TOPIC_QUESTIONS, type QuestionInfo as Question } from './questionIndex'
import { syllabusFor } from './syllabus'

// What matters for a role, in one place (docs/DATA_ARCHITECTURE.md). Each question has a tier per
// role: must-know (you'll almost certainly be asked it), essential (likely for your role), or
// other. A role's must-know and essential questions are "your list", which screens show first.
//
// Tiers live in ./tiers, one file per topic (named like the topic's URL slug), keyed by question
// number, while they're reviewed. Topics without a file aren't tiered yet, so nothing in them is on
// anyone's list.

export type Tier = ListTier | 'other'

type TierFile = Record<
  string,
  { tiers: Partial<Record<Role, Exclude<Tier, 'other'>>>; why: string }
>
const files = import.meta.glob<TierFile>('./tiers/*.json', { eager: true, import: 'default' })

const FILE_TOPIC: Record<string, Chapter> = {
  accounting: 'Accounting',
  ev: 'EV / Equity Value / Capital Structure',
  valuation: 'Valuation',
  ma: 'M&A',
  lbo: 'LBO / Sponsors',
  modeling: 'Financial Modeling / Excel Logic',
  markets: 'Corporate Finance / Markets',
  brainteasers: 'Brainteasers',
  industry: 'Industry / Deal Judgment',
  behavioral: 'Behavioral / Practical Judgment',
}

const BY_NUMBER: TierFile = Object.assign({}, ...Object.values(files))
const TIERED = new Set(
  Object.keys(files).map((path) => FILE_TOPIC[path.replace(/^.*\/|\.json$/g, '')]),
)

export const isTiered = (topic: Chapter) => TIERED.has(topic)

export const tierOf = (role: Role, x: Question): Tier => BY_NUMBER[x.number]?.tiers[role] ?? 'other'

const TIER_RANK: Record<Tier, number> = { 'must-know': 0, essential: 1, other: 2 }

// A topic's questions for the role: must-know, then essential, then the rest, each by number.
export const topicQuestionsFor = (role: Role, topic: Chapter) =>
  [...TOPIC_QUESTIONS[topic]].sort(
    (x, y) => TIER_RANK[tierOf(role, x)] - TIER_RANK[tierOf(role, y)],
  )

export type ListTopic<T extends Question = Question> = {
  topic: Chapter
  mustKnow: T[]
  essential: T[]
}

// Your list: each tiered topic in order of how much it matters for the role, must-know then
// essential, each by number.
export function yourList(role: Role): ListTopic[] {
  return chaptersFor(role)
    .filter(isTiered)
    .map((topic) => ({
      topic,
      mustKnow: TOPIC_QUESTIONS[topic].filter((x) => tierOf(role, x) === 'must-know'),
      essential: TOPIC_QUESTIONS[topic].filter((x) => tierOf(role, x) === 'essential'),
    }))
    .filter((t) => t.mustKnow.length + t.essential.length > 0)
}

// The list in the order it's shown, for stepping through it question by question.
export const yourListFlat = (role: Role) =>
  yourList(role).flatMap((t) => [...t.mustKnow, ...t.essential])

// Concepts take their tier from the questions: a concept is must-know for the role if a must-know
// question on the list tests it (in one of its scored key points), otherwise essential if an
// essential one does. Concepts no list question tests are left out.
export function conceptTiers(role: Role) {
  const out = new Map<string, Exclude<Tier, 'other'>>()
  for (const x of yourListFlat(role)) {
    const tier = tierOf(role, x)
    for (const id of conceptsOf(x))
      if (tier === 'must-know' || !out.has(id)) out.set(id, tier as Exclude<Tier, 'other'>)
  }
  return out
}

// How much of the role's list each study session teaches: of the concepts in its syllabus, how
// many are must-know and essential for the role, and how many there are in all. Sessions that teach
// none of the list are left out.
export function sessionCoverage(role: Role) {
  const tiers = conceptTiers(role)
  const out = new Map<string, { mustKnow: number; essential: number; total: number }>()
  for (const lesson of new Set(
    Object.values(TOPIC_QUESTIONS)
      .flat()
      .flatMap((x) => x.lessons ?? [x.lesson]),
  )) {
    const items = syllabusFor(lesson)
    const mustKnow = items.filter((i) => tiers.get(i.id) === 'must-know').length
    const essential = items.filter((i) => tiers.get(i.id) === 'essential').length
    if (mustKnow + essential) out.set(lesson, { mustKnow, essential, total: items.length })
  }
  return out
}
