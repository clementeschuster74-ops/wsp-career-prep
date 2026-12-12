import { MOCKS, milestones, mockProgress } from './behavioral'
import { technicalChaptersFor, type Role } from './curriculum'
import { lastScore, type DrillRecord, type Progress } from './progress'
import { bandOf } from './questionMeta'
import type { QuestionEntry as Question } from './questionIndex'
import { yourList, type ListTopic } from './relevance'

// Readiness: how ready the student is for a role, from how they've drilled (Home's level).
//
// Readiness rests on the role's always- and often-asked questions (see data/relevance; the list
// Questions opens on), not everything that might come up. Two things are measured on them, and
// shown separately, because they need different fixes:
//   coverage: how many of those questions they've practiced
//   strength: their average latest score on the ones they've practiced
// The first levels go by the lower of what the two support, so a few great drills can't look far
// along, and lots of shaky ones can't either. The top level is stricter: every always-asked
// question practiced with none Shaky (those are the ones they'll almost certainly get), 90% of
// the often-asked ones, and a GOAL_AVERAGE average. Each topic gets its level the same way from
// its own questions. Rarely-asked questions are extra practice and don't count. Students see bands
// (questionMeta's bandOf), never these numbers. Topics come in
// the list's order, the same as the Question Bank's topic tabs.
//
// This measures Technical only. Behavioral questions count toward the role's Behavioral
// milestones instead (data/behavioral), and `readiness` puts the two together.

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
// The top level's share of the often-asked questions practiced.
export const TOP = { usually: 0.9 }

const round1 = (n: number) => Math.round(n * 10) / 10
const practicedIn = (xs: Question[], drills: Record<string, DrillRecord>) =>
  xs.filter((x) => lastScore(drills[x.id]) !== undefined)
// Shaky on the latest try: the questions to redo first.
const isLow = (x: Question, drills: Record<string, DrillRecord>) =>
  bandOf(lastScore(drills[x.id])) === 'shaky'

// Coverage and strength over the always- and often-asked questions, the level they support, and
// what's left to the top level.
function measure(always: Question[], usually: Question[], drills: Record<string, DrillRecord>) {
  const core = [...always, ...usually]
  const scores = core.map((x) => lastScore(drills[x.id])).filter((n) => n !== undefined)
  const practiced = scores.length
  const coverage = core.length ? practiced / core.length : 0
  const strength = practiced ? round1(scores.reduce((a, b) => a + b, 0) / practiced) : null
  const alwaysPracticed = practicedIn(always, drills).length
  const alwaysLow = always.filter((x) => isLow(x, drills)).length
  const usuallyPracticed = practicedIn(usually, drills).length
  const usuallyNeeded = Math.ceil(TOP.usually * usually.length)
  // What the top level takes in practice: every always-asked question and 90% of the often-asked.
  const topNeeded = always.length + usuallyNeeded
  const topPracticed = alwaysPracticed + Math.min(usuallyPracticed, usuallyNeeded)
  const top =
    core.length > 0 &&
    topPracticed === topNeeded &&
    alwaysLow === 0 &&
    (strength ?? 0) >= GOAL_AVERAGE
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
  // always-asked ones still Shaky and raise the average.
  const toGoal = {
    more: topNeeded - topPracticed,
    strength: GOAL_AVERAGE,
    needsStrength: core.length > 0 && ((strength ?? 0) < GOAL_AVERAGE || alwaysLow > 0),
    alwaysLow,
  }
  const done = level === LEVELS.length - 1
  // How close to the goal, 0 to 1: its parts weighed equally.
  const parts = core.length
    ? [
        topNeeded ? topPracticed / topNeeded : 1,
        Math.min(1, (strength ?? 0) / GOAL_AVERAGE) * (alwaysLow ? 0.9 : 1),
      ]
    : []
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

// How many more of the always- and often-asked questions to practice for the next level (Home's
// "18 questions to Associate"); 0 at the top, or when only the average holds it back.
export function questionsToNext(m: Measure) {
  if (m.done) return 0
  if (m.levelIndex === NEEDS.length - 1) return m.toGoal.more
  return Math.max(0, Math.ceil(NEEDS[m.levelIndex + 1].coverage * m.total) - m.practiced)
}

export type TopicGrade = Measure &
  ListTopic & {
    // Always- and often-asked questions not practiced yet, and practiced ones by latest band: Shaky,
    // and Almost There.
    untested: Question[]
    practicedQuestions: Question[]
    low: Question[]
    mid: Question[]
  }

export function topicGrade(t: ListTopic, drills: Record<string, DrillRecord>): TopicGrade {
  // Always-asked first, so its next step starts with them
  const core = [...t.always, ...t.usually]
  return {
    ...measure(t.always, t.usually, drills),
    ...t,
    untested: core.filter((x) => lastScore(drills[x.id]) === undefined),
    practicedQuestions: practicedIn(core, drills),
    low: core.filter((x) => isLow(x, drills)),
    mid: core.filter((x) => bandOf(lastScore(drills[x.id])) === 'almost'),
  }
}

// Every technical topic on the role's list, in the list's order, and all of them together.
// Behavioral is left out: it's measured by milestones, not by this.
export function reportCard(role: Role, drills: Record<string, DrillRecord>) {
  const technical = technicalChaptersFor(role)
  const list = yourList(role).filter((t) => technical.includes(t.topic))
  const overall = measure(
    list.flatMap((t) => t.always),
    list.flatMap((t) => t.usually),
    drills,
  )
  return { overall, topics: list.map((t) => topicGrade(t, drills)) }
}

// A role's readiness (decided in docs/unified-version-plan.md, N3): Technical, the level students
// see (Managing Director is ready), plus the Behavioral milestones and the three mocks to pass.
// Ready means Technical at the top and every milestone done.
export function readiness(role: Role, progress: Progress): Readiness {
  if (last?.role !== role || last.progress !== progress)
    last = { role, progress, is: measureReadiness(role, progress) }
  return last.is
}
// The last answer, kept: Home, the student model and the achievements each ask as Home opens, and
// saved progress is replaced, never changed in place.
let last: { role: Role; progress: Progress; is: Readiness } | undefined
function measureReadiness(role: Role, progress: Progress) {
  const card = reportCard(role, progress.drills)
  const list = milestones(role, progress)
  const behavioral = {
    milestones: list,
    done: list.filter((m) => m.done).length,
    total: list.length,
  }
  return {
    role,
    card,
    technical: card.overall,
    behavioral,
    mocks: Object.fromEntries(MOCKS.map((k) => [k, mockProgress(role, progress, k)])) as Record<
      (typeof MOCKS)[number],
      ReturnType<typeof mockProgress>
    >,
    ready: card.overall.done && behavioral.done === behavioral.total,
  }
}
export type Readiness = ReturnType<typeof measureReadiness>
