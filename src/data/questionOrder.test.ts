import { expect, test } from 'vitest'
import { CHAPTERS, ROLES, chaptersFor, type Chapter, type Role } from './curriculum'
import { isOwn, lastScore, scoreBandOf, type DrillRecord } from './progress'
import { SORTS, type Question, type SortId } from './questionMeta'
import { tierOf } from './relevance'
import { TOPIC_QUESTIONS, chapterOf, matchesSearch } from './questions'
import { orderQuestions } from './questionOrder'
import { normalize } from '@/lib/utils'

// Frozen Wave 1 comparator: a separate oracle keeps the locale, ties and unscored-last contract.
function before(
  xs: Question[],
  sort: SortId,
  role: Role,
  drills: Record<string, DrillRecord>,
  topicOf: (x: Question) => Chapter | undefined,
) {
  const byRole = chaptersFor(role)
  const [by, dir] = sort.split('-')
  const key = (x: Question): number | undefined =>
    by === 'asked'
      ? { always: 0, usually: 1, sometimes: 2, other: 3 }[tierOf(role, x)]
      : by === 'difficulty'
        ? { easy: 0, medium: 1, hard: 2 }[x.difficulty]
        : by === 'score'
          ? lastScore(drills[x.id])
          : 0
  const up = by === 'asked' ? dir !== 'asc' : by === 'number' ? dir !== 'desc' : dir === 'asc'
  const byNumber = (a: Question, b: Question) =>
    (byRole.indexOf(topicOf(a)!) - byRole.indexOf(topicOf(b)!) ||
      Number(isOwn(a)) - Number(isOwn(b)) ||
      a.number.localeCompare(b.number, undefined, { numeric: true })) *
    (by === 'number' && !up ? -1 : 1)
  return [...xs].sort((a, b) => {
    const ka = key(a),
      kb = key(b)
    if (ka === kb) return byNumber(a, b)
    if (ka === undefined) return 1
    if (kb === undefined) return -1
    return up ? ka - kb : kb - ka
  })
}

test('every role and sort retains search/filter result order, ties, own questions and unscored placement', () => {
  const own: Question[] = [
    {
      id: 'my-one',
      number: 'MY-2',
      lesson: '',
      q: 'Équity ETFs and swaps',
      a: 'synthetic answeronlyneedle',
      difficulty: 'easy',
    },
    {
      id: 'my-two',
      number: 'MY-10',
      lesson: '',
      q: 'Cash flow',
      a: 'CAPEX and DCF',
      difficulty: 'hard',
    },
  ]
  const all = [...CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c]), ...own]
  const topicOf = (x: Question): Chapter | undefined =>
    x.id === own[0].id ? 'Accounting' : chapterOf(x)
  const drills: Record<string, DrillRecord> = Object.fromEntries(
    all
      .filter((_, i) => i % 3 !== 0)
      .map((x, i) => [
        x.id,
        {
          at: i,
          verdict: 'almost',
          attempts: [
            {
              at: i,
              verdict: 'almost',
              points: Array.from({ length: 10 }, (_, j) => (j < i % 11 ? 'hit' : 'missed')),
            },
          ],
        },
      ]),
  )
  const starred = new Set(all.filter((_, i) => i % 7 === 0).map((x) => x.id))
  const weak = new Set(all.filter((_, i) => i % 11 === 0).map((x) => x.id))
  const queries = [
    '',
    'net income',
    'ETF',
    'SWAPS',
    'ACC-12',
    'ACC-2',
    '  cash  ',
    '$100',
    'answeronlyneedle',
    'Équity',
    'CAPEX',
    'zzzznotfound',
    ...all
      .filter((x) => x.variants?.length)
      .slice(0, 3)
      .map((x) => x.variants![0]),
    ...all.filter((_, i) => i % 401 === 0).map((x) => x.a.slice(20, 40)),
  ]
  for (const role of ROLES)
    for (const query of queries) {
      const q = normalize(query.trim())
      const legacy = (x: Question) =>
        !q || normalize(`${x.number} ${[x.q, ...(x.variants ?? [])].join(' ')} ${x.a}`).includes(q)
      const filters = [
        () => true,
        (x: Question) => tierOf(role, x) === 'always',
        (x: Question) => x.difficulty === 'hard',
        (x: Question) => scoreBandOf(drills[x.id]) === 'none',
        (x: Question) => starred.has(x.id) || weak.has(x.id),
      ]
      for (const filter of filters) {
        const expected = all.filter((x) => legacy(x) && filter(x))
        const actual = all.filter((x) => matchesSearch(x, q) && filter(x))
        for (const { id: sort } of SORTS.filter((s) => s.id !== 'review'))
          expect(orderQuestions(actual, sort, role, drills, topicOf).map((x) => x.id)).toEqual(
            before(expected, sort, role, drills, topicOf).map((x) => x.id),
          )
      }
    }
}, 20_000)

test('review order puts the weakest drill first, the longest undrilled-since breaking ties, unscored last', () => {
  const q = (n: string) =>
    ({ id: n, number: n, lesson: '', q: n, a: '', difficulty: 'easy' }) as Question
  const attempt = (verdict: 'hit' | 'missed', at: number) => ({
    verdict,
    at,
    asked: [],
    attempts: [{ at, verdict, points: [verdict === 'hit' ? 'hit' : 'missed'] }],
  })
  const drills = {
    a: attempt('hit', 10),
    b: attempt('missed', 30),
    c: attempt('missed', 20),
  } as unknown as Record<string, DrillRecord>
  const order = orderQuestions(
    [q('a'), q('b'), q('c'), q('d')],
    'review',
    'Investment Banking',
    drills,
    () => 'Accounting',
  )
  expect(order.map((x) => x.id)).toEqual(['c', 'b', 'a', 'd'])
})
