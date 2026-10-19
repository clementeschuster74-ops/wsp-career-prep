import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
import { ROLES } from '@/data/curriculum'
import type { Verdict } from '@/data/drill'
import { resultOf, selectTest, testItems, testTopics, TEST_SIZE } from '@/data/placement'
import type { DrillRecord, Placement } from '@/data/progress'
import { chapterOf, questionById } from '@/data/questions'
import { yourListFlat } from '@/data/relevance'

// Real outputs of the web's placement.ts for the native parity test
// (Apple/Tests/PlacementTests.swift). Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/placement.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

type Point = 'hit' | 'partial' | 'missed'
const record = (at: number, verdict: Verdict, points: Point[]): DrillRecord => ({
  verdict,
  at,
  attempts: [{ at, verdict, points }],
})
const VERDICTS: Verdict[] = ['ready', 'almost', 'needs-work']

test('placement goldens', () => {
  // Drill histories over each role's list: none; every third question scored; every third
  // question drilled with no points (lastScore undefined, so still "not drilled yet").
  const patterns = (role: string): Record<string, Record<string, DrillRecord>> => {
    const list = yourListFlat(role, 'focused')
    const of = (points: (i: number) => Point[]) =>
      Object.fromEntries(
        list
          .filter((_, i) => i % 3 === 0)
          .map((x, i) => [x.id, record(i, VERDICTS[i % 3], points(i))]),
      )
    return {
      none: {},
      scored: of((i) => (i % 2 ? ['hit', 'missed', 'partial'] : ['hit'])),
      unscored: of(() => []),
    }
  }
  const select = ROLES.flatMap((role) =>
    Object.entries(patterns(role)).flatMap(([pattern, drills]) =>
      [TEST_SIZE, 20, 7, 300].map((size) => ({
        role,
        pattern,
        drills,
        size,
        ids: selectTest(role, drills, size),
      })),
    ),
  )

  // Answers for one test per role: per topic, the first two wrong (dropped), wrong then right,
  // one answer from before the test started (ignored), and a later retry after the first answer
  // (the first since the start counts). Plus an id the bank doesn't have.
  const items = ROLES.map((role) => {
    const ids = selectTest(role, {})
    const test: Placement = { role, items: [...ids, 'no-such-question-1'], startedAt: 100, byRules: 0 }
    const topics = [...new Set(ids.map((id) => chapterOf(questionById(id)!)))]
    const drills: Record<string, DrillRecord> = {}
    topics.forEach((topic, t) => {
      const mine = ids.filter((id) => chapterOf(questionById(id)!) === topic)
      const [a, b, c] = mine
      const kind = t % 4
      if (kind === 0) {
        drills[a] = record(101, 'needs-work', ['missed'])
        if (b) drills[b] = record(102, 'needs-work', ['missed'])
        if (c) drills[c] = record(50, 'ready', ['hit'])
      } else if (kind === 1) {
        drills[a] = record(101, 'needs-work', ['missed'])
        if (b) drills[b] = record(102, 'almost', ['hit', 'missed'])
      } else if (kind === 2) {
        drills[a] = {
          verdict: 'ready',
          at: 200,
          attempts: [
            { at: 50, verdict: 'needs-work', points: ['missed'] },
            { at: 150, verdict: 'almost', points: ['partial'] },
            { at: 200, verdict: 'ready', points: ['hit'] },
          ],
        }
        if (b) drills[b] = { verdict: 'ready', at: 120 }
      }
    })
    const list = testItems(test, drills)
    return {
      test,
      drills,
      items: list.map((i) => ({
        id: i.question.id,
        topic: i.topic,
        result: i.result,
        dropped: i.dropped,
      })),
      topics: testTopics(list),
    }
  })

  out('placement.json', {
    TEST_SIZE,
    results: Object.fromEntries(VERDICTS.map((v) => [v, resultOf(v)])),
    select,
    items,
  })
})
