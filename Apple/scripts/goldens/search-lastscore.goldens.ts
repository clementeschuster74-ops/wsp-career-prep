import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { format, resolveConfig } from 'prettier'
import { test } from 'vitest'
import { CHAPTERS, CURRICULA } from '@/data/curriculum'
import { outOf10, type Delivery, type PointResult } from '@/data/drill'
import { lastScore, scoreBandOf, type DrillRecord } from '@/data/progress'
import { bandLabel, type Question } from '@/data/questionMeta'
import { QUESTIONS, TOPIC_QUESTIONS, matchesSearch, wordingsOf } from '@/data/questions'
import { normalize } from '@/lib/utils'

// Real outputs of the web's normalize (utils.ts), matchesSearch (questions.ts), outOf10 (drill.ts)
// and lastScore, scoreBandOf, scoreLabel (progress.ts) for the native parity tests. Never edit the
// JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/search-lastscore.vitest.config.ts
// Written as the repo's Prettier formats it, so `prettier --check .` (scripts/check.sh) passes.
const out = async (name: string, data: unknown) => {
  const filepath = fileURLToPath(new URL(name, import.meta.url))
  const options = await resolveConfig(filepath)
  writeFileSync(filepath, await format(JSON.stringify(data), { ...options, filepath }))
}

// FNV-1a over UTF-16 code units, so a long text is checked without storing it.
const fnv = (s: string) => {
  let h = 2166136261
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619) >>> 0
  return h
}

const bank = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
const haystack = (x: Question) => `${x.number} ${wordingsOf(x).join(' ')} ${x.a}`

test('normalize goldens', async () => {
  const texts = [
    // Spec §11 and §4.1.
    'ETFs',
    'Swaps',
    'is',
    'as',
    'class',
    'Équity',
    '$100',
    'swaps',
    // The web tests' queries (questionData.test.ts, questionOrder.test.ts).
    '',
    'net income',
    'ETF',
    'SWAPS',
    'DCF',
    'ACC-12',
    'ACC-2',
    'Cash',
    '3.5%',
    'EBITDA',
    'watch out:',
    'über',
    'zzzznotfound',
    'private equity',
    'capex',
    '  cash  ',
    'answeronlyneedle',
    'CAPEX',
    // Word rules: stems of two or more, digits, underscores, runs of s, punctuation, case.
    'ss',
    'sss',
    'ass',
    'bus',
    'gas',
    'its',
    "it's",
    'LBOs',
    'M&As',
    'EV/EBITDAs',
    '1990s',
    '10s',
    '2s',
    'a1s',
    'foo_bars',
    '_bars',
    'bars_',
    'x_s',
    'CAPEXs',
    'IRRs.',
    '(DCFs)',
    'P/Es,',
    'S&Ps',
    'multiples-based',
    'cross-holdings',
    'pre-taxes',
    'swaps:swaps;swaps',
    'tab\tseparated\tvalues',
    'new\nlines\r\nhere',
    'Sales & Trading',
    'Hedge Fund / Equity Research',
    'Corporate FP&A',
    // Non-ASCII ends a word; lowercasing is Unicode's, including the final sigma.
    'cafés',
    'naïves',
    'résumés',
    'Straße',
    'STRASSE',
    'İstanbuls',
    'Kelvins',
    'Kelvins',
    'ΟΔΟΣ',
    'ΣΑΣ Σ',
    'ΑΣ.',
    'Σ',
    'ΑΣ́',
    'ΑΣ́Α',
    'Ǆs',
    'ǅS',
    'Ⅻs',
    'ᾈs',
    'ŉS',
    'és',
    'cafés',
    'x̀ys',
    'emoji😀s',
    '😀tests',
    'ﬁles',
    'ﬀs',
    'ＡＢＳ',
    ' trims ',
    '﻿trims﻿',
    '\u0085trims\u0085',
    ' trims ',
    '　trims　',
    '​trims​',
    '᠎trims᠎',
    '\u000btrims\u000c',
    '\u001ctrims\u001f',
    ' ́trims ',
    // Curly quotes and dashes as the bank writes them.
    '“Cash flows”',
    'company’s',
    'companies’',
    'deals—mergers',
    '50–60 hours',
  ]
  // Every distinct whitespace-separated word of the bank that ends in an s or holds a non-ASCII
  // character: the cases normalize changes or that need Unicode lowercasing.
  const words = new Set<string>()
  for (const x of bank)
    for (const w of haystack(x).split(/\s+/))
      if (/[sS][^A-Za-z0-9_]*$/.test(w) || /[^\p{ASCII}]/u.test(w)) words.add(w)
  await out('normalize.json', {
    cases: texts.map((text) => ({
      text,
      lower: text.toLowerCase(),
      normalized: normalize(text),
      trimmed: text.trim(),
    })),
    words: [...words].sort().map((w) => [w, normalize(w)]),
  })
})

test('search goldens', async () => {
  // Every bank question's search text, checked by length and hash.
  const haystacks = bank.map((x) => {
    const n = normalize(haystack(x))
    return { id: x.id, length: n.length, fnv: fnv(n) }
  })

  // questionData.test.ts: each topic's questions in source order (sections in curriculum order),
  // its queries, and which questions match, as positions in the topic.
  const queries = [
    '',
    'net income',
    'ETFs',
    'SWAPS',
    'DCF',
    'ACC-12',
    'Cash',
    '3.5%',
    '$100',
    'EBITDA',
    'watch out:',
    'über',
    'zzzznotfound',
    'private equity',
    'capex',
  ]
  for (const x of Object.values(QUESTIONS)
    .flat()
    .filter((_, i) => i % 173 === 0))
    queries.push(x.a.slice(15, 45))
  const topics = CHAPTERS.map((chapter) => {
    const list = CURRICULA[chapter].flatMap((s) => QUESTIONS[s.id] ?? [])
    return {
      topic: chapter,
      ids: list.map((x) => x.id),
      matches: queries.map((query) => {
        const q = normalize(query.trim())
        return list.flatMap((x, i) => (matchesSearch(x, q) ? [i] : []))
      }),
    }
  })

  // questionOrder.test.ts: the bank plus two own questions, its queries, and the matches.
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
  const corpus = [...bank, ...own]
  const corpusQueries = [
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
    ...corpus
      .filter((x) => x.variants?.length)
      .slice(0, 3)
      .map((x) => x.variants![0]),
    ...corpus.filter((_, i) => i % 401 === 0).map((x) => x.a.slice(20, 40)),
  ].map((query) => {
    const q = normalize(query.trim())
    return { query, q, matches: corpus.flatMap((x, i) => (matchesSearch(x, q) ? [i] : [])) }
  })

  await out('search.json', {
    haystacks,
    queries,
    topics,
    own,
    corpus: corpus.map((x) => x.id),
    corpusQueries,
  })
})

test('lastScore goldens', async () => {
  const RESULTS: PointResult[] = ['hit', 'partial', 'missed']
  // Every list of up to 3 point results in every order, then every hit/partial/missed mix of 4 to
  // 12 points (the score depends only on the counts).
  const lists: PointResult[][] = [[]]
  for (let n = 1; n <= 3; n++)
    for (let k = 0; k < 3 ** n; k++)
      lists.push(Array.from({ length: n }, (_, j) => RESULTS[Math.floor(k / 3 ** j) % 3]))
  const ordered = lists.length
  for (let n = 4; n <= 12; n++)
    for (let h = 0; h <= n; h++)
      for (let p = 0; p <= n - h; p++)
        lists.push([
          ...Array<PointResult>(h).fill('hit'),
          ...Array<PointResult>(p).fill('partial'),
          ...Array<PointResult>(n - h - p).fill('missed'),
        ])
  const helps = [undefined, false, true]
  // Delivery (how the answer was built) only caps a score at 9; a drill from before it was judged
  // has none.
  const deliveries: (Delivery | undefined)[] = [undefined, 'pass', 'fail']
  const scores = lists.flatMap((points) =>
    helps.flatMap((helped) =>
      deliveries.map((delivery) => ({
        points,
        helped: helped ?? null,
        delivery: delivery ?? null,
        score: outOf10(points, helped, delivery),
      })),
    ),
  )

  // Records: none, no attempts, empty attempts, a last attempt with no points after a scored one,
  // and one record per ordered points list and help (after an earlier attempt that must not count).
  const records: (DrillRecord | undefined)[] = [
    undefined,
    { verdict: 'ready', at: 1 },
    { verdict: 'almost', at: 2, attempts: [] },
    {
      verdict: 'needs-work',
      at: 4,
      asked: ['first wording', 'second wording'],
      attempts: [
        { at: 3, verdict: 'ready', points: ['hit', 'hit'] },
        { at: 4, verdict: 'needs-work', points: [], wording: 'second wording' },
      ],
    },
  ]
  for (const [i, points] of lists.slice(0, ordered).entries())
    for (const helped of helps)
      for (const delivery of deliveries)
        records.push({
          verdict: 'almost',
          at: 1760400000000 + i,
          attempts: [
            { at: 1760300000000, verdict: 'ready', points: ['hit'], helped: true },
            {
              at: 1760400000000 + i,
              verdict: 'almost',
              points,
              ...(helped === undefined ? {} : { helped }),
              ...(delivery === undefined ? {} : { delivery }),
              takeaway: 'Missed the tax shield.',
            },
          ],
        })
  await out('lastScore.json', {
    scores,
    records: records.map((record) => ({
      record: record ?? null,
      lastScore: lastScore(record) ?? null,
      band: scoreBandOf(record),
      // The student-facing label: a band name ("Not Drilled" without a score), never a number.
      label: bandLabel(lastScore(record)),
    })),
  })
})
