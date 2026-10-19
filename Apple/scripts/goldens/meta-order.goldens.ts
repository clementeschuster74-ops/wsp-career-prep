import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
import { CHAPTERS, ROLES, type Chapter } from '@/data/curriculum'
import { scoreBandOf, type DrillRecord } from '@/data/progress'
import {
  DIFFICULTIES,
  LIST_TIERS,
  SCORE_BANDS,
  SORTS,
  TAGS,
  TIER_LABEL,
  bandLabel,
  bandOf,
  type Question,
} from '@/data/questionMeta'
import { orderQuestions } from '@/data/questionOrder'
import { TOPIC_QUESTIONS, chapterOf, matchesSearch } from '@/data/questions'
import { tierOf } from '@/data/relevance'
import { normalize } from '@/lib/utils'

// Real outputs of the web's questionMeta.ts, questionOrder.ts and Array.prototype.sort for the
// native parity tests. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/meta-order.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

test('questionMeta goldens', () => {
  // bandOf / bandLabel at every whole score, the halves between (an average lands in the band
  // below the next one), and no score.
  const scores = [undefined, null, ...Array.from({ length: 21 }, (_, i) => i / 2)]
  const bands = scores.map((score) => ({
    score: score ?? null,
    undefined: score === undefined,
    band: bandOf(score),
    label: bandLabel(score),
  }))
  out('questionMeta.json', { LIST_TIERS, TIER_LABEL, SORTS, DIFFICULTIES, SCORE_BANDS, TAGS, bands })
})

test('questionOrder goldens', () => {
  // The corpus, own questions, topics and drills of src/data/questionOrder.test.ts.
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
  const index = new Map(all.map((x, i) => [x, i]))
  // Every role and sort over the whole corpus, as positions in it. Identical orders are stored
  // once.
  const orders: number[][] = []
  const seen = new Map<string, number>()
  const cases = ROLES.flatMap((role) =>
    SORTS.map(({ id: sort }) => {
      const order = orderQuestions(all, sort, role, drills, topicOf).map((x) => index.get(x)!)
      const key = order.join(',')
      if (!seen.has(key)) seen.set(key, orders.push(order) - 1)
      return { role, sort, order: seen.get(key)! }
    }),
  )
  // The web test's queries and filters: the corpus questions each role, query and filter leaves
  // (positions in the corpus), the inputs the web test sorts.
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
  const search = {
    queries,
    subsets: ROLES.map((role) =>
      queries.map((query) => {
        const q = normalize(query.trim())
        const filters = [
          () => true,
          (x: Question) => tierOf(role, x) === 'always',
          (x: Question) => x.difficulty === 'hard',
          (x: Question) => scoreBandOf(drills[x.id]) === 'none',
          (x: Question) => starred.has(x.id) || weak.has(x.id),
        ]
        return filters.map((f) =>
          all.filter((x) => matchesSearch(x, q) && f(x)).map((x) => index.get(x)!),
        )
      }),
    ),
  }
  out('questionOrder.json', {
    corpus: all.map((x) => x.id),
    own,
    drills,
    search,
    cases,
    orders,
  })
})

test('stable sort goldens', () => {
  // Many equal keys, so stability decides most of the order.
  const keys = Array.from({ length: 300 }, (_, i) => (i * 7919 + 13) % 17)
  const order = keys
    .map((k, i) => ({ k, i }))
    .sort((a, b) => a.k - b.k)
    .map((x) => x.i)
  const descending = keys
    .map((k, i) => ({ k, i }))
    .sort((a, b) => b.k - a.k)
    .map((x) => x.i)
  out('stableSort.json', { keys, ascending: order, descending })
})
