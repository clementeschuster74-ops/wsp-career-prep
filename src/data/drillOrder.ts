import { CHAPTER_SHORT, chaptersFor, type Chapter, type Role } from './curriculum'
import { setQuestions as storySetQuestions, type QuestionSet } from './behavioral'
import { lastScore, type DrillRecord } from './progress'
import { chapterOf, questionByNumber, questionsByIds, TOPIC_QUESTIONS } from './questionIndex'
import type { QuestionEntry as Question } from './questionMeta'
import { askTierOf, inPrep, TIER_RANK, tierOf } from './relevance'
import { PAGE_PATH, questionsUrl, type DrillSet, type QuestionView } from '@/lib/routes'

// What drills drill. A category's main drills are its two sets, Core (its always-asked questions)
// and Depth (its often-asked), the same as Home's path stages: a topic is the size of a study
// session, mostly a question or two, too few to drill on its own, so a topic's drill is second to
// its study session. Shared by Home, Jump Back In and the sidebar's History, so they all agree on
// what's next. Every drill is a sealed set (see lib/routes DrillSet) opened from `from`, where Back
// and the end of the set return.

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
// A set's drill, at `number`, opened from `from` (All questions unless told where from).
export const drillSetUrl = (
  drillSet: DrillSet,
  number: string,
  from: string = PAGE_PATH['question-bank'],
) => questionsUrl({ ...AT, drillSet, from }, number, true)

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

// A drill set's questions in the order it goes in, for the sealed drill (frozen at its start, see
// lib/run). `starred` is the student's starred question ids.
export function drillSetQuestions(
  role: Role,
  set: DrillSet,
  starred: Record<string, unknown>,
): Question[] {
  switch (set.kind) {
    case 'core':
      return setQuestions(role, set.topic, 'always')
    case 'depth':
      return setQuestions(role, set.topic, 'usually')
    case 'lesson':
      return drillQuestions(role, set.topic, set.lesson)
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
