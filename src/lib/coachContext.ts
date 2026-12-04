import { focusAreas } from '@/data/focus'
import { bandLabel, bandOf } from '@/data/questionMeta'
import { learnerModel } from '@/data/learner'
import { planApplies, planWeek, weekItems } from '@/data/plan'
import { currentProgress, lastScore } from '@/data/progress'
import {
  chapterOf,
  questionsByIds,
  withText,
  type QuestionInfo as Question,
} from '@/data/questionText'
import { reportCard } from '@/data/readiness'
import { askTierOf } from '@/data/relevance'
import { findLesson } from '@/data/sessions'
import { currentGoals } from '@/lib/goals'
import { currentLearner } from '@/lib/learner'
import { currentRole } from '@/lib/role'

// What the AI Coach knows about the student, sent with each Coach chat request (coach/embedded.js
// reads it through lib/coachBridge) so "quiz a weak area" or "build a prep plan" starts from their
// real data: the student model (data/learner.ts: goals, level, the path, topics in the role's
// priority order, recent practice), plus their name and bank, the study plan's current week, and the questions
// behind their weak spots, each with its number and wording so the Coach can ask it. Only what is
// saved; empty lists mean nothing yet. JSON, at most MAX_CONTEXT characters.
export const MAX_CONTEXT = 3000

const asked = (x: Question, score?: number) => ({
  number: x.number,
  topic: chapterOf(x) ?? 'own question',
  question: x.q.length > 90 ? x.q.slice(0, 89) + '…' : x.q,
  ...(score === undefined ? {} : { lastDrill: bandLabel(score) }),
})

export function coachContext(now = Date.now()): string {
  const progress = currentProgress()
  const goals = currentGoals()
  const role = currentRole()
  const { drills, sessions } = progress
  const score = (id: string) => lastScore(drills[id])
  const card = reportCard(role, drills)
  const { concepts } = focusAreas(drills, {}, sessions)
  const tagged = (tag: string) =>
    Object.keys(progress.tags).filter((id) => progress.tags[id] === tag)
  const weak = tagged('weak')
  const plan = planApplies(progress.plan, role, goals.interviewDate) ? progress.plan! : null
  const week = plan ? planWeek(plan, now) : 0
  const summary = {
    name: currentLearner().name || null,
    bank: goals.bank || null,
    ...learnerModel(role, progress, goals, now),
    // The model's own plan line and weak concepts, replaced by these fuller ones.
    studyPlan: plan && {
      week: `${week + 1} of ${plan.weeks.length}`,
      focus: plan.weeks[week].focus,
      thisWeek: weekItems(plan, week, progress).map((i) => ({
        [i.kind]: i.kind === 'session' ? (findLesson(i.id)?.lesson.title ?? i.id) : i.id,
        done: i.done,
      })),
    },
    markedWeak: questionsByIds(weak).map((x) => asked(x, score(x.id))),
    weakConcepts: concepts.map((c) => ({
      concept: c.concept.title,
      topic: c.concept.topic,
      missedIn: c.missedIn.map((x) => x.number),
    })),
    lowestScores: questionsByIds(Object.keys(drills))
      .filter((x) => !weak.includes(x.id) && bandOf(score(x.id)) !== 'nailed')
      .sort((a, b) => score(a.id)! - score(b.id)!)
      .map((x) => asked(x, score(x.id))),
    // Always-asked questions for this role not practiced yet, two per topic, by priority.
    notPracticedYet: card.topics
      .flatMap((t) => t.untested.filter((x) => askTierOf(role, x) === 'always').slice(0, 2))
      .map((x) => asked(withText(x))),
    starred: questionsByIds(Object.keys(progress.starred)).map((x) => x.number),
    mastered: questionsByIds(tagged('mastered')).map((x) => x.number),
  }
  // To fit: lists shrink together down to 3 entries, then the least useful facts go, then lists
  // shrink to their first entries, so the Coach always gets complete JSON.
  const facts = summary as Record<string, unknown>
  const lists = [
    'recent',
    'notPracticedYet',
    'lowestScores',
    'markedWeak',
    'weakConcepts',
    'starred',
    'mastered',
    'placementTopics',
  ]
  const shrink = (max: number) => () => {
    for (const key of lists) if (Array.isArray(facts[key])) facts[key] = facts[key].slice(0, max)
  }
  const drop = [
    'placementTopics',
    'conceptsUnderstood',
    'last7Days',
    'study',
    'mastered',
    'starred',
  ]
  const steps = [
    ...[8, 7, 6, 5, 4, 3].map(shrink),
    ...drop.map((key) => () => delete facts[key]),
    shrink(2),
    shrink(1),
  ]
  for (const step of steps) {
    if (JSON.stringify(facts).length <= MAX_CONTEXT) break
    step()
  }
  return JSON.stringify(facts).slice(0, MAX_CONTEXT)
}
