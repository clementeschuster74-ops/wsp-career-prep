import type { Chapter, Role } from './curriculum'
import type { Verdict } from './drill'
import { conceptsOf } from './focus'
import type { TestResult } from './planSchema'
import { lastScore, type DrillRecord, type Placement } from './progress'
import {
  chapterOf,
  questionById,
  QUESTION_INFO,
  type QuestionEntry as Question,
} from './questionIndex'
import { yourList } from './relevance'
import quick from 'virtual:wsp-data/quick'

// The placement test (docs/CURRENT_STATE.md): about 50 questions from the role's list, one
// answer each, scored like a drill. Only questions labelled as quick placement items are used:
// answerable aloud in about 2 minutes and scored on their key points (./placement, one file per
// question file, keyed by question number).

const QUICK = new Set(
  Object.entries(QUESTION_INFO).flatMap(([section, questions]) =>
    questions.filter((_, i) => quick[section][i] === '1').map((x) => x.number),
  ),
)
export const isQuick = (x: Question) => QUICK.has(x.number)

export const TEST_SIZE = 50
// The countdown on each question: a pace, never a cut-off.
export const SECONDS_PER_QUESTION = 90

// A drill verdict as a test result: ready is right, almost is partly right, the rest wrong.
export const resultOf = (v: Verdict): TestResult =>
  v === 'ready' ? 'right' : v === 'almost' ? 'partly' : 'wrong'

const RANK = { easy: 0, medium: 1, hard: 2 }
const SPREAD = ['easy', 'medium', 'hard', 'medium'] as const

// `n` of a pool, one at a time: questions not drilled yet first, then the difficulty next in the
// easy, medium, hard spread, then ones testing a concept no earlier pick tests; ties by number.
function pick(
  pool: Question[],
  n: number,
  drills: Record<string, DrillRecord>,
  tested: Set<string>,
) {
  const left = [...pool]
  const out: Question[] = []
  while (out.length < n && left.length) {
    const want = SPREAD[out.length % SPREAD.length]
    const value = (x: Question) =>
      (lastScore(drills[x.id]) === undefined ? 4 : 0) +
      (x.difficulty === want ? 2 : 0) +
      (conceptsOf(x).some((c) => !tested.has(c)) ? 1 : 0)
    const best = left.reduce((a, b) => (value(b) > value(a) ? b : a))
    left.splice(left.indexOf(best), 1)
    out.push(best)
    conceptsOf(best).forEach((c) => tested.add(c))
  }
  return out
}

// The test for a role: each topic's share in proportion to its list (always-asked counted
// double), at least 2; about two thirds always-asked within a topic. Topics take turns, easier
// questions first within each. The same progress always gives the same test.
export function selectTest(role: Role, drills: Record<string, DrillRecord>, size = TEST_SIZE) {
  const topics = yourList(role)
    .map((t) => ({ must: t.always.filter(isQuick), extra: t.usually.filter(isQuick) }))
    .filter((t) => t.must.length + t.extra.length)
  const room = (t: (typeof topics)[number]) => t.must.length + t.extra.length
  const weight = (t: (typeof topics)[number]) => 2 * t.must.length + t.extra.length
  const total = topics.reduce((n, t) => n + weight(t), 0)
  const quota = topics.map((t) => Math.min(2, room(t)))
  const gap = (i: number) => (weight(topics[i]) / total) * size - quota[i]
  for (let left = size - quota.reduce((a, b) => a + b, 0); left > 0; left--) {
    // The topic furthest below its fair share that still has questions.
    let best = -1
    topics.forEach((t, i) => {
      if (quota[i] < room(t) && (best < 0 || gap(i) > gap(best))) best = i
    })
    if (best < 0) break
    quota[best]++
  }
  const tested = new Set<string>()
  const perTopic = topics.map((t, i) => {
    const must = Math.min(
      t.must.length,
      Math.max(quota[i] - t.extra.length, Math.round((quota[i] * 2) / 3)),
    )
    return [
      ...pick(t.must, must, drills, tested),
      ...pick(t.extra, quota[i] - must, drills, tested),
    ].sort((a, b) => RANK[a.difficulty] - RANK[b.difficulty])
  })
  const order: string[] = []
  for (let round = 0; perTopic.some((list) => list[round]); round++)
    for (const list of perTopic) if (list[round]) order.push(list[round].id)
  return order
}

export type TestItem = {
  question: Question
  topic: Chapter
  // How its answer went, once it's scored (the first drill while the test was open).
  result: TestResult | null
  // Dropped: the topic's first two answers were both wrong, so it needs studying, not more testing.
  dropped: boolean
}

export function testItems(test: Placement, drills: Record<string, DrillRecord>): TestItem[] {
  const items = test.items.flatMap((id) => {
    const question = questionById(id)
    if (!question) return []
    // Answers after the test ended are practice, not the test's.
    const answer = drills[id]?.attempts?.find(
      (a) => a.at >= test.startedAt && (!test.finishedAt || a.at <= test.finishedAt),
    )
    return [
      { question, topic: chapterOf(question), result: answer ? resultOf(answer.verdict) : null },
    ]
  })
  const stopped = new Set(
    [...new Set(items.map((i) => i.topic))].filter((topic) => {
      const [a, b] = items.filter((i) => i.topic === topic)
      return a?.result === 'wrong' && b?.result === 'wrong'
    }),
  )
  return items.map((i) => ({ ...i, dropped: !i.result && stopped.has(i.topic) }))
}

// Right, partly right and wrong for each topic, in the test's order, and whether it stopped early.
export function testTopics(items: TestItem[]) {
  return [...new Set(items.map((i) => i.topic))].map((topic) => {
    const mine = items.filter((i) => i.topic === topic)
    const n = (r: TestResult) => mine.filter((i) => i.result === r).length
    return {
      topic,
      right: n('right'),
      partly: n('partly'),
      wrong: n('wrong'),
      stopped: mine.some((i) => i.dropped),
    }
  })
}
