import { chaptersFor, type Chapter, type Role } from './curriculum'
import { lastScore, type DrillRecord } from './progress'
import { TOPIC_QUESTIONS, type QuestionInfo as Question } from './questionIndex'
import { tierOf, yourList } from './relevance'

// The Report Card: how ready the student is for a role, from how they've drilled.
//
// Readiness rests on the must-know questions on the role's list (see data/relevance; about 45 per
// role), not everything that might come up. Two things are measured on them, and shown separately,
// because they need different fixes:
//   coverage: how many of those questions they've practiced
//   strength: their average latest score on the ones they've practiced
// The level is the lower of what each supports, so a few great drills can't look ready, and lots of
// shaky ones can't either. The list's essential questions are the extra credit for the top level.
// Each topic gets the same level from its own must-know questions. A topic with no must-know for
// the role isn't graded (a level from a handful of essential questions wouldn't mean the same), and
// topics come in the list's order, the same as the Question Bank's topic tabs. The Red Book's
// topic priorities (Core, Important, ...) aren't shown: the list already reflects them.

// Career-ladder labels are tongue-in-cheek; drills still measure practice, not interview outcomes.
export const LEVELS = ['Intern', 'Analyst', 'Associate', 'Managing Director'] as const
export type Level = (typeof LEVELS)[number]
// What each level needs (index = level): share of the core set practiced, and average score.
const NEEDS = [
  { coverage: 0, strength: 0 },
  { coverage: 0.25, strength: 6 },
  { coverage: 0.6, strength: 7.5 },
  { coverage: 0.85, strength: 8.5 },
]
// The top level also needs half the essential questions practiced.
const STRONG_EXTRA = 0.5

const round1 = (n: number) => Math.round(n * 10) / 10

// Coverage and strength over a set of questions, and the level they support.
function measure(core: Question[], extra: Question[], drills: Record<string, DrillRecord>) {
  const scores = core.map((x) => lastScore(drills[x.id])).filter((n) => n !== undefined)
  const practiced = scores.length
  const coverage = core.length ? practiced / core.length : 0
  const strength = practiced ? round1(scores.reduce((a, b) => a + b, 0) / practiced) : null
  const extraCoverage = extra.length
    ? extra.filter((x) => lastScore(drills[x.id]) !== undefined).length / extra.length
    : 1
  let level = 0
  for (let i = 1; i < NEEDS.length; i++) {
    const meets =
      coverage >= NEEDS[i].coverage &&
      (strength ?? 0) >= NEEDS[i].strength &&
      (i < 3 || extraCoverage >= STRONG_EXTRA)
    if (meets) level = i
    else break
  }
  // How far along the way to the next level they are (the ladder's fill): the lesser of the
  // coverage and strength progress, since the slower one is what holds them back.
  const target = NEEDS[level + 1]
  const along = (value: number, from: number, to: number) =>
    to > from ? Math.min(1, Math.max(0, (value - from) / (to - from))) : 1
  const progress = target
    ? Math.min(
        along(coverage, NEEDS[level].coverage, target.coverage),
        along(strength ?? 0, level ? NEEDS[level].strength : 0, target.strength),
      )
    : 1
  // The goal is the top level, Managing Director; the others are milestones on the way. What's
  // left to reach it, in the order to do it: practice the rest of the core questions, raise the
  // average, then practice half the extra (essential) ones.
  const goal = NEEDS[NEEDS.length - 1]
  const mustNeeded = Math.ceil(goal.coverage * core.length)
  const extraPracticed = extra.filter((x) => lastScore(drills[x.id]) !== undefined).length
  const extraNeeded = Math.ceil(STRONG_EXTRA * extra.length)
  const toGoal = {
    more: Math.max(0, mustNeeded - practiced),
    strength: goal.strength,
    needsStrength: core.length > 0 && (strength ?? 0) < goal.strength,
    extraMore: Math.max(0, extraNeeded - extraPracticed),
  }
  const done = level === NEEDS.length - 1
  // How close to the goal, 0 to 1: the three parts weighed equally. A topic with no always-asked
  // questions for the role (not graded) only has the frequently-asked part.
  const extraProgress = extraNeeded ? Math.min(1, extraPracticed / extraNeeded) : 1
  const goalProgress = done
    ? 1
    : !core.length
      ? extraProgress
      : ((mustNeeded ? Math.min(1, practiced / mustNeeded) : 1) +
          Math.min(1, (strength ?? 0) / goal.strength) +
          extraProgress) /
        3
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
  topic: Chapter
  // False when the topic has no must-know questions for the role: no level, just its essential
  // questions (how many, and how many practiced).
  graded: boolean
  essential: number
  essentialPracticed: number
  // Must-know questions not practiced yet, and practiced ones by latest score: under 5, and 5–7.
  untested: Question[]
  practicedQuestions: Question[]
  low: Question[]
  mid: Question[]
  // Essential questions not practiced yet.
  essentialUntested: Question[]
}

export function topicGrade(
  topic: Chapter,
  role: Role,
  drills: Record<string, DrillRecord>,
): TopicGrade {
  const questions = TOPIC_QUESTIONS[topic]
  const must = questions.filter((x) => tierOf(role, x) === 'must-know')
  const essential = questions.filter((x) => tierOf(role, x) === 'essential')
  return {
    ...measure(must, essential, drills),
    topic,
    graded: must.length > 0,
    essential: essential.length,
    essentialPracticed: essential.filter((x) => lastScore(drills[x.id]) !== undefined).length,
    untested: must.filter((x) => lastScore(drills[x.id]) === undefined),
    practicedQuestions: must.filter((x) => lastScore(drills[x.id]) !== undefined),
    low: must.filter((x) => (lastScore(drills[x.id]) ?? 10) < 5),
    mid: must.filter((x) => {
      const n = lastScore(drills[x.id])
      return n !== undefined && n >= 5 && n <= 7
    }),
    essentialUntested: essential.filter((x) => lastScore(drills[x.id]) === undefined),
  }
}

export function reportCard(role: Role, drills: Record<string, DrillRecord>) {
  // Every topic on the role's list, in the list's order.
  const list = yourList(role)
  const topics = chaptersFor(role)
    .filter((c) => list.some((t) => t.topic === c))
    .map((c) => topicGrade(c, role, drills))
  // Measured on the list's must-know questions, with its essential ones as extra credit.
  const overall = measure(
    list.flatMap((t) => t.mustKnow),
    list.flatMap((t) => t.essential),
    drills,
  )
  return { overall, topics }
}
