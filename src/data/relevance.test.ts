import { expect, test } from 'vitest'
import { ROLES } from './curriculum'
import { questionByNumber, TOPIC_QUESTIONS } from './questionIndex'
import { askTierOf, inPrep, tierOf, yourList, yourListFlat } from './relevance'
import files from 'virtual:wsp-data/tiers'
import { questionsUrl, readQuestionView } from '@/lib/routes'

const all = Object.values(TOPIC_QUESTIONS).flat()
const rated = Object.assign({}, ...Object.values(files)) as Record<
  string,
  { tiers: Record<string, string> }
>

test('every question is rated for all 6 roles', () => {
  expect(ROLES).toHaveLength(6)
  expect(all).toHaveLength(1852)
  for (const x of all)
    for (const r of ROLES)
      expect(['always', 'usually', 'sometimes', 'never']).toContain(rated[x.number]?.tiers[r])
  // The opening accounting question is always asked for Investment Banking
  expect(askTierOf('Investment Banking', questionByNumber('ACC-1')!)).toBe('always')
})

test('a question keeps its real rating; never is off the list; only always and usually are prep', () => {
  const ib = 'Investment Banking'
  for (const x of all) {
    const t = askTierOf(ib, x)
    expect(tierOf(ib, x)).toBe(t === 'never' ? 'other' : t)
    expect(inPrep(ib, x)).toBe(t === 'always' || t === 'usually')
  }
})

test('Your list for Investment Banking: 63 always-asked and 146 usually-asked, no rarely-asked', () => {
  const list = yourList('Investment Banking')
  expect(list.flatMap((t) => t.always)).toHaveLength(63)
  expect(list.flatMap((t) => t.usually)).toHaveLength(146)
  expect(yourListFlat('Investment Banking')).toHaveLength(209)
  // The 124 rarely-asked ones are rated, but on no list
  const rarely = all.filter((x) => askTierOf('Investment Banking', x) === 'sometimes')
  expect(rarely).toHaveLength(124)
  expect(rarely.some((x) => yourListFlat('Investment Banking').includes(x))).toBe(false)
})

test('old links with the earlier tier ids land on the new ones', () => {
  const view = (q: string) => readQuestionView(new URLSearchParams(q))
  expect(view('list=yours&tier=must-know').tiers).toEqual(['always'])
  expect(view('tier=essential').tiers).toEqual(['usually'])
  expect(questionsUrl(view('list=yours&tier=must-know&score=none'))).toBe(
    '/questions?list=yours&tier=always&score=none',
  )
})
