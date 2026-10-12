import type { Role } from './curriculum'
import { isWatchOut, outOf10, type PointResult } from './drill'
import {
  replaceProgress,
  type Conversation,
  type DrillRecord,
  type MockInterview,
} from './progress'
import type { QuestionInfo as Question } from './questionMeta'
import { yourList } from './relevance'
import { syllabusFor } from './syllabus'
import { midSentence } from '@/lib/utils'

// Demo progress, for people reviewing the prototype: a made-up student partway through preparing
// for the role, so the Report Card, Your list's filters, For you and the sidebar have something to
// show. Built from the role's list, so it fits whichever role is picked. It replaces the browser's
// progress (Reset clears it). Deterministic: the same role always gets the same history.
//
// The first four topics on the list, in order:
//   1. every always-asked question strong, and half the frequently-asked: Managing Director
//   2. two thirds of its always-asked, scoring 7–9: Associate, more to practice
//   3. every always-asked, two of them under 5: Analyst, redo those
//   4. two always-asked at 6–7: Analyst, four more to practice
// The rest untouched. Plus a few stars, two study sessions (one done, one part way), and a
// finished mock interview whose answers are saved as drills, as a real one's are.

const DAY = 24 * 60 * 60 * 1000

// A drill's key point results that score `score` out of 10 on this question.
function pointsFor(x: Question, score: number): PointResult[] {
  const n = (x.keyPoints ?? []).filter((p) => !isWatchOut(p)).length || 4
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
  const list = yourList(role).filter((t) => t.mustKnow.length > 0)
  const [t1, t2, t3, t4] = list
  const drills: Record<string, DrillRecord> = {}
  const add = (qs: Question[], scores: number[], daysAgo: number) =>
    qs.forEach((x, i) => {
      drills[x.id] = drill(x, [scores[i % scores.length]], daysAgo - i * 0.3)
    })

  if (t1) {
    add(t1.mustKnow, [10, 9, 9, 10, 8, 9], 12)
    add(t1.essential.slice(0, Math.ceil(t1.essential.length / 2)), [9, 8, 10], 10)
    // One they came back to and improved
    const first = t1.mustKnow[0]
    drills[first.id] = drill(first, [5, 10], 13)
  }
  // About two thirds of its always-asked questions: enough for Associate, short of the goal
  if (t2) add(t2.mustKnow.slice(0, Math.ceil(t2.mustKnow.length * 0.65)), [8, 8, 7, 9], 8)
  if (t3) add(t3.mustKnow, [3, 4, 8, 8, 9, 7], 5)
  if (t4) add(t4.mustKnow.slice(0, 2), [6, 7], 2)

  const starred: Record<string, true> = {}
  for (const x of [t2?.mustKnow[4], t4?.mustKnow[3], t1?.essential.at(-1)])
    if (x) starred[x.id] = true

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
  study(t1?.mustKnow[0], true, 11)
  study(t3?.mustKnow[0], false, 4)

  // A finished mock interview on the first two topics.
  const mocks: Record<string, MockInterview> = {}
  const asked = [t1?.mustKnow[1], t2?.mustKnow[0], t1?.mustKnow[3]].filter(
    (x): x is Question => !!x,
  )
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
        topics: [t1.topic, t2?.topic].filter(Boolean) as string[],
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
  })
}
