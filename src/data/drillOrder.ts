import { CHAPTER_SHORT, CURRICULA, chaptersFor, type Chapter, type Role } from './curriculum'
import { setQuestions as storySetQuestions, type QuestionSet } from './behavioral'
import { lastScore, scoreBandOf, type DrillRecord } from './progress'
import { chapterOf, questionByNumber, questionsByIds, TOPIC_QUESTIONS } from './questionIndex'
import type { QuestionInfo as Question } from './questionMeta'
import { askTierOf, inPrep, TIER_RANK, tierOf } from './relevance'
import { PAGE_PATH, questionsUrl, type DrillSet, type QuestionView } from '@/lib/routes'

// What drills drill. A category's main drills are its two sets, Core (its always-asked questions)
// and Depth (its often-asked), the same as Home's path stages: a topic is the size of a study
// session, mostly a question or two, too few to drill on its own, so a topic's drill is second to
// its study session. Shared by the Drills tab, Home, Jump Back In and the sidebar's History, so
// they all agree on what's next. Every drill is a sealed set (see lib/routes DrillSet) opened from
// `from`, where Back and the end of the set return.

// The Drills tab, where a drill started without a `from` returns.
export const DRILLS_URL = `${PAGE_PATH['question-bank']}?list=drills`

const AT: QuestionView = {
  yours: false,
  topic: null,
  tiers: [],
  q: '',
  difficulties: [],
  scores: [],
  tags: [],
  starred: false,
  concept: null,
  page: 1,
}
// A set's drill, at `number`, opened from `from`.
export const drillSetUrl = (drillSet: DrillSet, number: string, from = DRILLS_URL) =>
  questionsUrl({ ...AT, drillSet, from }, number, true)

const byNumber = (a: Question, b: Question) =>
  a.number.localeCompare(b.number, undefined, { numeric: true })
// A drill's questions go always asked first, then often, each by number.
const drillOrder = (role: Role) => (a: Question, b: Question) =>
  TIER_RANK[tierOf(role, a)] - TIER_RANK[tierOf(role, b)] || byNumber(a, b)

// A topic's drill: its questions in the student's prep (always and often asked).
export const drillQuestions = (role: Role, topic: Chapter, lessonId: string) =>
  TOPIC_QUESTIONS[topic]
    .filter((x) => x.lesson === lessonId && inPrep(role, x))
    .sort(drillOrder(role))
export const drillUrl = (topic: Chapter, lessonId: string, number: string, from?: string) =>
  drillSetUrl({ kind: 'lesson', topic, lesson: lessonId }, number, from)

// A topic's extra practice: its rarely asked questions, by number. Never part of the prep,
// readiness or Up next.
export const extraQuestions = (role: Role, topic: Chapter, lessonId: string) =>
  TOPIC_QUESTIONS[topic]
    .filter((x) => x.lesson === lessonId && askTierOf(role, x) === 'sometimes')
    .sort(byNumber)
export const extraUrl = (topic: Chapter, lessonId: string, number: string, from?: string) =>
  drillSetUrl({ kind: 'extra', topic, lesson: lessonId }, number, from)

// How much a topic matters for the student: its questions weighted by how often they're asked.
const WEIGHT = { always: 3, usually: 1, sometimes: 0, never: 0 }
export const topicWeight = (role: Role, questions: Question[]) =>
  questions.reduce((n, x) => n + WEIGHT[askTierOf(role, x)], 0)

const topicsOf = (topic: Chapter) =>
  CURRICULA[topic].flatMap((section, row) => section.lessons.map((lesson) => ({ lesson, row })))

// A category's topics with questions in the prep, most asked first (otherwise in curriculum
// order), each with its section's row (for the icon color) and its questions.
export function orderedTopics(role: Role, topic: Chapter) {
  return topicsOf(topic)
    .map((s) => ({ ...s, questions: drillQuestions(role, topic, s.lesson.id) }))
    .filter((s) => s.questions.length > 0)
    .sort((a, b) => topicWeight(role, b.questions) - topicWeight(role, a.questions))
}

// A category's topics with no questions in the prep, only extra practice ("Less common for the
// role"): shown after the others, in curriculum order.
export function rareTopics(role: Role, topic: Chapter) {
  return topicsOf(topic).filter(
    (s) =>
      drillQuestions(role, topic, s.lesson.id).length === 0 &&
      extraQuestions(role, topic, s.lesson.id).length > 0,
  )
}

// A category's two sets: Core, its always-asked questions, and Depth, its often-asked.
export type SetTier = 'always' | 'usually'
export const SET_TIERS: SetTier[] = ['always', 'usually']
const SET_KIND = { always: 'core', usually: 'depth' } as const
const SET_WORD = { core: 'Core', depth: 'Depth' } as const
// "Core Accounting", "Depth M&A"
export const setName = (topic: Chapter, tier: SetTier) =>
  `${SET_WORD[SET_KIND[tier]]} ${CHAPTER_SHORT[topic]}`
// The set's questions, by number (the order a drill goes in).
export const setQuestions = (role: Role, topic: Chapter, tier: SetTier) =>
  TOPIC_QUESTIONS[topic].filter((x) => askTierOf(role, x) === tier).sort(byNumber)

// Where a set's drill picks up: the first question not drilled, else the lowest scoring (so a
// shaky one first).
export const tierStart = (xs: Question[], drills: Record<string, DrillRecord>) =>
  xs.find((x) => lastScore(drills[x.id]) === undefined) ??
  [...xs].sort((a, b) => (lastScore(drills[a.id]) ?? 0) - (lastScore(drills[b.id]) ?? 0))[0]
export const setUrl = (topic: Chapter, tier: SetTier, number: string, from?: string) =>
  drillSetUrl({ kind: SET_KIND[tier], topic }, number, from)
// A set's drill where it picks up; null for an empty set.
export function setStartUrl(
  role: Role,
  topic: Chapter,
  tier: SetTier,
  drills: Record<string, DrillRecord>,
  from?: string,
) {
  const xs = setQuestions(role, topic, tier)
  return xs.length ? setUrl(topic, tier, tierStart(xs, drills).number, from) : null
}

// Redo Shaky: a category's prep questions whose latest score is Shaky, always asked first.
export const redoQuestions = (role: Role, topic: Chapter, drills: Record<string, DrillRecord>) =>
  TOPIC_QUESTIONS[topic]
    .filter((x) => inPrep(role, x) && scoreBandOf(drills[x.id]) === 'shaky')
    .sort(drillOrder(role))
export const redoUrl = (topic: Chapter, number: string, from?: string) =>
  drillSetUrl({ kind: 'redo', topic }, number, from)
// From its first question; null when none is Shaky.
export function redoStartUrl(
  role: Role,
  topic: Chapter,
  drills: Record<string, DrillRecord>,
  from?: string,
) {
  const first = redoQuestions(role, topic, drills)[0]
  return first ? redoUrl(topic, first.number, from) : null
}

// What's next in a category: Core until every question in it is drilled, then Depth, then a redo
// of the Shaky ones. Nothing when all are drilled and none is Shaky.
export type UpNext = { kind: 'start' | 'continue' | 'redo'; name: string; url: string }
export function upNext(
  role: Role,
  topic: Chapter,
  drills: Record<string, DrillRecord>,
  from?: string,
): UpNext | null {
  for (const tier of SET_TIERS) {
    const xs = setQuestions(role, topic, tier)
    const fresh = xs.find((x) => scoreBandOf(drills[x.id]) === 'none')
    if (fresh)
      return {
        kind: xs.some((x) => drills[x.id]) ? 'continue' : 'start',
        name: setName(topic, tier),
        url: setUrl(topic, tier, fresh.number, from),
      }
  }
  const url = redoStartUrl(role, topic, drills, from)
  return url ? { kind: 'redo', name: 'Redo Shaky', url } : null
}

// A drill set's questions in the order it goes in, for the sealed drill (frozen at its start, see
// lib/run). `starred` is the student's starred question ids.
export function drillSetQuestions(
  role: Role,
  set: DrillSet,
  drills: Record<string, DrillRecord>,
  starred: Record<string, unknown>,
): Question[] {
  switch (set.kind) {
    case 'core':
      return setQuestions(role, set.topic, 'always')
    case 'depth':
      return setQuestions(role, set.topic, 'usually')
    case 'redo':
      return redoQuestions(role, set.topic, drills)
    case 'lesson':
      return drillQuestions(role, set.topic, set.lesson)
    case 'extra':
      return extraQuestions(role, set.topic, set.lesson)
    case 'starred': {
      // Topics in the role's order, then by number; the student's own questions last.
      const rank = (x: Question) => (chapterOf(x) ? chaptersFor(role).indexOf(chapterOf(x)) : 99)
      return questionsByIds(Object.keys(starred)).sort(
        (a, b) => rank(a) - rank(b) || byNumber(a, b),
      )
    }
    default:
      return storySetQuestions(role, set.kind as QuestionSet)
        .map((n) => questionByNumber(n))
        .filter((x): x is Question => !!x)
  }
}

// The Core and Depth sets the student has drilled in, newest first by their last drill, for the
// sidebar's History: each reopens where it picks up.
export function drillHistory(role: Role, drills: Record<string, DrillRecord>) {
  return chaptersFor(role)
    .flatMap((topic) =>
      SET_TIERS.flatMap((tier) => {
        const xs = setQuestions(role, topic, tier)
        const drilled = xs.filter((x) => drills[x.id])
        if (!drilled.length) return []
        return [
          {
            id: `drill ${SET_KIND[tier]}:${topic}`,
            title: setName(topic, tier),
            at: Math.max(...drilled.map((x) => drills[x.id].at)),
            to: setUrl(topic, tier, tierStart(xs, drills).number),
          },
        ]
      }),
    )
    .sort((a, b) => b.at - a.at)
}
