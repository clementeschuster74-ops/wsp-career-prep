import { focusAreas } from '@/data/focus'
import { bandLabel, bandOf } from '@/data/questionMeta'
import { learnerSummary } from '@/data/nextStep'
import { planApplies, planWeek, weekItems } from '@/data/plan'
import { currentProgress, lastScore } from '@/data/progress'
import { chapterOf, questionsByIds, type QuestionInfo as Question } from '@/data/questionIndex'
import { reportCard } from '@/data/readiness'
import { askTierOf } from '@/data/relevance'
import { findLesson } from '@/data/sessions'
import { currentGoals } from '@/lib/goals'
import { currentLearner } from '@/lib/learner'
import { currentRole } from '@/lib/role'

// What the AI Coach knows about the student, sent with each Coach chat request (coach/embedded.js
// reads it through lib/coachBridge) so "quiz a weak area" or "build a prep plan" starts from their
// real data: Progress's facts (learnerSummary: goals, level, topics in the role's priority order,
// recent practice), plus their name and bank, the study plan's current week, and the questions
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
  // Weak concepts by the session that teaches them, as Progress passes them (lib/weakLessons).
  const weakLessons: Record<string, string[]> = {}
  for (const c of concepts) (weakLessons[c.concept.lessons[0] ?? ''] ??= []).push(c.concept.title)
  const tagged = (tag: string) =>
    Object.keys(progress.tags).filter((id) => progress.tags[id] === tag)
  const weak = tagged('weak')
  const plan = planApplies(progress.plan, role, goals.interviewDate) ? progress.plan! : null
  const week = plan ? planWeek(plan, now) : 0
  const summary = {
    name: currentLearner().name || null,
    bank: goals.bank || null,
    ...learnerSummary(card, progress, role, goals, weakLessons, now),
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
      .map((x) => asked(x)),
    starred: questionsByIds(Object.keys(progress.starred)).map((x) => x.number),
    mastered: questionsByIds(tagged('mastered')).map((x) => x.number),
  }
  // Lists shrink together until it fits, so every fact keeps at least its first entries.
  const lists = [
    'recent',
    'notPracticedYet',
    'lowestScores',
    'markedWeak',
    'weakConcepts',
    'starred',
    'mastered',
  ] as const
  for (let max = 8; ; max--) {
    for (const key of lists) (summary[key] as unknown[]) = summary[key].slice(0, max)
    const text = JSON.stringify(summary)
    if (text.length <= MAX_CONTEXT || max === 1) return text.slice(0, MAX_CONTEXT)
  }
}
