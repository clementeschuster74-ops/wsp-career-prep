import { BEHAVIORAL_CHAPTER, type Role } from './curriculum'
import { isWatchOut, outOf10, type PointResult } from './drill'
import {
  replaceProgress,
  type Conversation,
  type DrillRecord,
  type MockInterview,
} from './progress'
import type { QuestionInfo as Question } from './questionMeta'
import { withText } from './questionText'
import { withKeyPoints } from './rubrics'
import { yourList } from './relevance'
import { syllabusFor } from './syllabus'
import { midSentence } from '@/lib/utils'

// Demo progress, for people reviewing the prototype: a made-up student partway through preparing
// for the role, so Home, the question filters, For you and the sidebar have something to
// show. Built from the role's list, so it fits whichever role is picked. It replaces the browser's
// progress (Reset clears it). Deterministic: the same role always gets the same history.
//
// The first four technical topics on the list, each by its always- and usually-asked
// questions, in order:
//   1. every one strong: Managing Director
//   2. two thirds of them, scoring 7–9: Associate, more to practice
//   3. every one, about a third of them under 5: Analyst, redo those
//   4. two at 6–7: Intern, more to practice
// The rest untouched. Plus a few stars, two study sessions (one done, one part way), and a
// finished mock interview whose answers are saved as drills, as a real one's are.

const DAY = 24 * 60 * 60 * 1000

// A drill's key point results that score `score` out of 10 on this question.
function pointsFor(x: Question, score: number): PointResult[] {
  const n = (withKeyPoints(x).keyPoints ?? []).filter((p) => !isWatchOut(p)).length || 4
  const hits = Math.round((score / 10) * n)
  return Array.from({ length: n }, (_, i) => (i < hits ? 'hit' : 'missed'))
}

const attempt = (x: Question, score: number, at: number) => ({
  at,
  verdict:
    score >= 8 ? ('ready' as const) : score >= 5 ? ('almost' as const) : ('needs-work' as const),
  points: pointsFor(x, score),
})

function drill(x: Question, scores: number[], daysAgo: number): DrillRecord {
  const attempts = scores.map((score, i) => attempt(x, score, Date.now() - (daysAgo - i) * DAY))
  const last = attempts.at(-1)!
  return { verdict: last.verdict, at: last.at, asked: [x.q], attempts }
}

export function loadDemoProgress(role: Role) {
  // Technical topics only, as Home's By topic lists them
  const list = yourList(role).filter((t) => t.topic !== BEHAVIORAL_CHAPTER)
  const [t1, t2, t3, t4] = list.map((t) => [...t.always, ...t.usually].map(withText))
  const drills: Record<string, DrillRecord> = {}
  const add = (qs: Question[], scores: number[], daysAgo: number) =>
    qs.forEach((x, i) => {
      drills[x.id] = drill(x, [scores[i % scores.length]], daysAgo - i * 0.3)
    })

  if (t1) {
    add(t1, [10, 9, 9, 10, 8, 9], 12)
    // One they came back to and improved
    const first = t1[0]
    drills[first.id] = drill(first, [5, 10], 13)
  }
  // About two thirds of its questions: enough for Associate, short of the goal
  if (t2) add(t2.slice(0, Math.ceil(t2.length * 0.65)), [8, 8, 7, 9], 8)
  if (t3) add(t3, [3, 4, 8, 8, 9, 7], 5)
  if (t4) add(t4.slice(0, 2), [6, 7], 2)

  const starred: Record<string, true> = {}
  for (const x of [t2?.[4], t4?.[3], t1?.at(-1)]) if (x) starred[x.id] = true

  // Study sessions: the one covering topic 1's first question, finished; topic 3's, part way.
  const sessions: Record<
    string,
    Record<string, { status: 'understood' | 'shaky'; at: number }>
  > = {}
  const conversations: Record<string, Conversation> = {}
  const study = (x: Question | undefined, done: boolean, daysAgo: number) => {
    if (!x || sessions[x.lesson]) return
    const items = syllabusFor(x.lesson)
    if (!items.length) return
    const at = Date.now() - daysAgo * DAY
    const marked = done ? items : items.slice(0, Math.min(3, items.length - 1))
    sessions[x.lesson] = Object.fromEntries(
      marked.map((c, i) => [
        c.id,
        { status: !done && i === marked.length - 1 ? 'shaky' : 'understood', at },
      ]),
    )
    const id = `demo-${x.lesson}`
    conversations[id] = {
      id,
      lessonId: x.lesson,
      startedAt: at - 20 * 60 * 1000,
      updatedAt: at,
      origin: { kind: 'drill', number: x.number },
      messages: [
        {
          from: 'coach',
          text: `Let's start with ${midSentence(marked[0].title)}. In your own words, how does it work?`,
        },
        { from: 'student', text: 'I think I have the idea, but I get stuck explaining why.' },
        {
          from: 'coach',
          text: done
            ? 'That covers everything in this session. Nicely done.'
            : `Good. Next, ${items[marked.length] ? midSentence(items[marked.length].title) : 'the last piece'}.`,
        },
      ],
      current: done ? 'done' : (items[marked.length]?.id ?? null),
      covered: marked.map((c) => c.id),
    }
  }
  study(t1?.[0], true, 11)
  study(t3?.[0], false, 4)

  // A finished mock interview on the first two topics.
  const mocks: Record<string, MockInterview> = {}
  const asked = [t1?.[1], t2?.[0], t1?.[3]].filter((x): x is Question => !!x)
  if (asked.length) {
    const at = Date.now() - 3 * DAY
    // Each answer scored like a drill, from its key points
    const scores = asked.map((x, i) => outOf10(pointsFor(x, [9, 7, 8][i])))
    for (const [i, x] of asked.entries()) {
      const attempts = [...(drills[x.id]?.attempts ?? []), attempt(x, scores[i], at)]
      drills[x.id] = { verdict: attempts.at(-1)!.verdict, at, asked: [x.q], attempts }
    }
    mocks['demo-mock'] = {
      id: 'demo-mock',
      role,
      setup: {
        mix: 'technical',
        topics: [list[0].topic, list[1]?.topic].filter(Boolean) as string[],
        source: 'all',
        difficulty: 'adaptive',
        length: 'quick',
      },
      startedAt: at - 15 * 60 * 1000,
      updatedAt: at,
      done: true,
      target: 'medium',
      rounds: [
        {
          turns: asked.flatMap((x) => [
            { from: 'coach' as const, text: x.q },
            { from: 'student' as const, text: 'Here’s how I’d walk through it…' },
          ]),
          answers: asked.map((x, i) => ({
            number: x.number,
            asked: x.q,
            score: scores[i],
            takeaway:
              scores[i] >= 8
                ? 'Clear and well structured.'
                : 'Right idea; tighten the explanation.',
          })),
        },
      ],
      summary: {
        overall: 'A solid technical round. Your answers were structured and mostly complete.',
        strengths: ['Clear structure', 'Good use of examples'],
        improve: ['Tie each answer back to why it matters', 'Be more concise on follow-ups'],
      },
    }
  }

  replaceProgress({
    starred,
    tags: {},
    drills,
    focus: {},
    sessions,
    conversations,
    mocks,
    notes: {},
    mine: {},
    sets: {},
    log: [],
    badges: {},
    games: {},
  })
}
