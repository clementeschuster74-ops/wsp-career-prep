import { expect, test } from 'vitest'
import { ROLES } from './curriculum'
import { questionByNumber, TOPIC_QUESTIONS } from './questionIndex'
import { askTierOf, inPrep, tierOf, yourList, yourListFlat } from './relevance'
import ratings from 'virtual:wsp-data/tiers'
import { questionsUrl, readQuestionView } from '@/lib/routes'

const all = Object.values(TOPIC_QUESTIONS).flat()
// The source: one file per topic, each question's rating per role by its number.
const rated: Record<string, { tiers: Record<string, string> }> = Object.assign(
  {},
  ...Object.values(import.meta.glob('./askTiers/*.json', { eager: true, import: 'default' })),
)

test('every question is rated for all 6 roles, and keeps the rating its file gives it', () => {
  expect(ROLES).toHaveLength(6)
  expect(ratings.roles).toEqual(ROLES)
  expect(all).toHaveLength(1852)
  expect(Object.keys(rated).sort()).toEqual(all.map((x) => x.number).sort())
  for (const x of all)
    for (const r of ROLES) {
      expect(['always', 'usually', 'sometimes', 'never']).toContain(rated[x.number]?.tiers[r])
      expect(askTierOf(r, x)).toBe(rated[x.number].tiers[r])
    }
  // The student's own questions aren't rated.
  expect(askTierOf('Investment Banking', { ...all[0], number: 'MY-1' })).toBe('never')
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
    '/questions?tier=always&score=none',
  )
})
