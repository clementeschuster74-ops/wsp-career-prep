import { expect, test } from 'vitest'
import { ROLES } from './curriculum'
import { questionByNumber, TOPIC_QUESTIONS } from './questionIndex'
import { askTierOf, tierOf, yourList, yourListFlat } from './relevance'
import files from 'virtual:wsp-data/tiers'
import { questionsUrl, readQuestionView } from '@/lib/routes'

const all = Object.values(TOPIC_QUESTIONS).flat()
const rated = Object.assign({}, ...Object.values(files)) as Record<
  string,
  { tiers: Record<string, string> }
>

test('every question is rated for all 6 roles', () => {
  expect(ROLES).toHaveLength(6)
  expect(all).toHaveLength(2104)
  for (const x of all)
    for (const r of ROLES)
      expect(['always', 'usually', 'sometimes', 'never']).toContain(rated[x.number]?.tiers[r])
  // The opening accounting question is always asked for Investment Banking
  expect(askTierOf('Investment Banking', questionByNumber('ACC-1')!)).toBe('always')
})

test('Focused is always + usually; Comprehensive adds sometimes; never is off either way', () => {
  const ib = 'Investment Banking'
  for (const x of all) {
    const t = askTierOf(ib, x)
    expect(tierOf(ib, 'focused', x)).toBe(t === 'always' || t === 'usually' ? t : 'other')
    expect(tierOf(ib, 'comprehensive', x)).toBe(t === 'never' ? 'other' : t)
  }
})

test('Your list for Investment Banking: 28 always-asked and 287 usually-asked', () => {
  const list = yourList('Investment Banking', 'focused')
  expect(list.flatMap((t) => t.always)).toHaveLength(28)
  expect(list.flatMap((t) => t.usually)).toHaveLength(287)
  expect(list.flatMap((t) => t.sometimes)).toHaveLength(0)
  expect(yourListFlat('Investment Banking', 'focused')).toHaveLength(315)
  // Comprehensive adds the 1,319 sometimes-asked ones
  expect(yourListFlat('Investment Banking', 'comprehensive')).toHaveLength(315 + 1319)
})

test('old links with the earlier tier ids land on the new ones', () => {
  const view = (q: string) => readQuestionView(new URLSearchParams(q))
  expect(view('list=yours&tier=must-know').tiers).toEqual(['always'])
  expect(view('tier=essential').tiers).toEqual(['usually'])
  expect(questionsUrl(view('list=yours&tier=must-know&score=none'))).toBe(
    '/questions?list=yours&tier=always&score=none',
  )
})
