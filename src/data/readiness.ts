import type { Role } from './curriculum'
import { lastScore, type DrillRecord } from './progress'
import type { QuestionInfo as Question } from './questionIndex'
import { yourList, type ListTopic } from './relevance'
import type { Depth } from '@/lib/role'

// The Report Card: how ready the student is for a role, from how they've drilled.
//
// Readiness rests on the role's always- and usually-asked questions (see data/relevance; the list
// Questions opens on), not everything that might come up. Two things are measured on them, and
// shown separately, because they need different fixes:
//   coverage: how many of those questions they've practiced
//   strength: their average latest score on the ones they've practiced
// The first levels go by the lower of what the two support, so a few great drills can't look far
// along, and lots of shaky ones can't either. The top level is stricter: every always-asked
// question practiced with none under 5 (those are the ones they'll almost certainly get), 90% of
// the usually-asked ones, a GOAL_AVERAGE average, and at Comprehensive depth a quarter of the
// sometimes-asked ones. Each topic gets its level the same way from its own questions; a topic with
// only sometimes-asked ones for the role isn't graded. Topics come in the list's order, the same as
// the Question Bank's topic tabs.

// Career-ladder labels are tongue-in-cheek; drills still measure practice, not interview outcomes.
export const LEVELS = ['Intern', 'Analyst', 'Associate', 'Managing Director'] as const
export type Level = (typeof LEVELS)[number]
// The average the top level takes: the goal for every score.
export const GOAL_AVERAGE = 8.5
// What the levels below the top need (index = level): share of the questions practiced, and
// average score.
const NEEDS = [
  { coverage: 0, strength: 0 },
  { coverage: 0.25, strength: 6 },
  { coverage: 0.6, strength: 7.5 },
]
// The top level's share of the usually-asked questions practiced, and of the sometimes-asked ones
// at Comprehensive depth.
const TOP = { usually: 0.9, extra: 0.25 }

const round1 = (n: number) => Math.round(n * 10) / 10
const practicedIn = (xs: Question[], drills: Record<string, DrillRecord>) =>
  xs.filter((x) => lastScore(drills[x.id]) !== undefined)
// Under 5 on the latest try: the questions to redo first.
const isLow = (x: Question, drills: Record<string, DrillRecord>) =>
  (lastScore(drills[x.id]) ?? 10) < 5

// Coverage and strength over the always- and usually-asked questions, the level they support, and
// what's left to the top level (which `extra`, the sometimes-asked ones at Comprehensive depth, also
// counts toward).
function measure(
  always: Question[],
  usually: Question[],
  extra: Question[],
  drills: Record<string, DrillRecord>,
) {
  const core = [...always, ...usually]
  const scores = core.map((x) => lastScore(drills[x.id])).filter((n) => n !== undefined)
  const practiced = scores.length
  const coverage = core.length ? practiced / core.length : 0
  const strength = practiced ? round1(scores.reduce((a, b) => a + b, 0) / practiced) : null
  const alwaysPracticed = practicedIn(always, drills).length
  const alwaysLow = always.filter((x) => isLow(x, drills)).length
  const usuallyPracticed = practicedIn(usually, drills).length
  const usuallyNeeded = Math.ceil(TOP.usually * usually.length)
  const extraPracticed = practicedIn(extra, drills).length
  const extraNeeded = Math.ceil(TOP.extra * extra.length)
  // What the top level takes in practice: every always-asked question and 90% of the usually-asked.
  const topNeeded = always.length + usuallyNeeded
  const topPracticed = alwaysPracticed + Math.min(usuallyPracticed, usuallyNeeded)
  const top =
    core.length > 0 &&
    topPracticed === topNeeded &&
    alwaysLow === 0 &&
    (strength ?? 0) >= GOAL_AVERAGE &&
    extraPracticed >= extraNeeded
  let level = 0
  for (let i = 1; i < NEEDS.length; i++) {
    if (coverage >= NEEDS[i].coverage && (strength ?? 0) >= NEEDS[i].strength) level = i
    else break
  }
  if (level === NEEDS.length - 1 && top) level = LEVELS.length - 1
  // How far along the way to the next level they are (the ladder's fill): the lesser of the
  // practice and strength progress, since the slower one is what holds them back.
  const along = (value: number, from: number, to: number) =>
    to > from ? Math.min(1, Math.max(0, (value - from) / (to - from))) : 1
  const progress =
    level === LEVELS.length - 1
      ? 1
      : level === NEEDS.length - 1
        ? Math.min(
            topNeeded ? topPracticed / topNeeded : 1,
            along(strength ?? 0, NEEDS[level].strength, GOAL_AVERAGE),
          )
        : Math.min(
            along(coverage, NEEDS[level].coverage, NEEDS[level + 1].coverage),
            along(strength ?? 0, level ? NEEDS[level].strength : 0, NEEDS[level + 1].strength),
          )
  // The goal is the top level, Managing Director; the others are milestones on the way. What's
  // left to reach it, in the order to do it: practice the questions still needed, redo the
  // always-asked ones under 5 and raise the average, then (at Comprehensive depth) practice some
  // sometimes-asked ones.
  const toGoal = {
    more: topNeeded - topPracticed,
    strength: GOAL_AVERAGE,
    needsStrength: core.length > 0 && ((strength ?? 0) < GOAL_AVERAGE || alwaysLow > 0),
    alwaysLow,
    extraMore: Math.max(0, extraNeeded - extraPracticed),
  }
  const done = level === LEVELS.length - 1
  // How close to the goal, 0 to 1: its parts weighed equally (the extra only when there is one). A
  // topic with only sometimes-asked questions (not graded) only has that part.
  const extraProgress = extraNeeded ? Math.min(1, extraPracticed / extraNeeded) : 1
  const parts = [
    ...(core.length
      ? [
          topNeeded ? topPracticed / topNeeded : 1,
          Math.min(1, (strength ?? 0) / GOAL_AVERAGE) * (alwaysLow ? 0.9 : 1),
        ]
      : []),
    ...(extraNeeded ? [extraProgress] : []),
  ]
  const goalProgress = done ? 1 : parts.reduce((a, b) => a + b, 0) / (parts.length || 1)
  return {
    level: LEVELS[level],
    levelIndex: level,
    progress,
    done,
    toGoal,
    goalProgress,
    practiced,
    total: core.length,
    coverage,
    strength,
  }
}
export type Measure = ReturnType<typeof measure>

export type TopicGrade = Measure & {
  topic: ListTopic['topic']
  // False when the topic has no always- or usually-asked questions for the role: no level, just its
  // sometimes-asked ones (how many, and how many practiced).
  graded: boolean
  extra: number
  extraPracticed: number
  // Always- and usually-asked questions not practiced yet, and practiced ones by latest score:
  // under 5, and 5–7.
  untested: Question[]
  practicedQuestions: Question[]
  low: Question[]
  mid: Question[]
  // Sometimes-asked questions (Comprehensive depth) not practiced yet.
  extraUntested: Question[]
}

export function topicGrade(t: ListTopic, drills: Record<string, DrillRecord>): TopicGrade {
  // Always-asked first, so its next step starts with them
  const core = [...t.always, ...t.usually]
  return {
    ...measure(t.always, t.usually, t.sometimes, drills),
    topic: t.topic,
    graded: core.length > 0,
    extra: t.sometimes.length,
    extraPracticed: practicedIn(t.sometimes, drills).length,
    untested: core.filter((x) => lastScore(drills[x.id]) === undefined),
    practicedQuestions: practicedIn(core, drills),
    low: core.filter((x) => isLow(x, drills)),
    mid: core.filter((x) => {
      const n = lastScore(drills[x.id])
      return n !== undefined && n >= 5 && n <= 7
    }),
    extraUntested: t.sometimes.filter((x) => lastScore(drills[x.id]) === undefined),
  }
}

// Every topic on the role's list at the student's depth, in the list's order, and all of them
// together.
export function reportCard(role: Role, depth: Depth, drills: Record<string, DrillRecord>) {
  const list = yourList(role, depth)
  const overall = measure(
    list.flatMap((t) => t.always),
    list.flatMap((t) => t.usually),
    list.flatMap((t) => t.sometimes),
    drills,
  )
  return { overall, topics: list.map((t) => topicGrade(t, drills)) }
}
