import { expect, test } from 'vitest'
import { PASS } from '@/data/behavioral'
import { suggestionsFor } from './suggestions'

test('a suggested mock from a short list still asks enough questions to pass', () => {
  const picks = suggestionsFor('Investment Banking', () => 2, {})
  for (const id of ['needs-work', 'starred']) {
    const s = picks.find((x) => x.id === id)!
    expect(s.setup.count).toBe(PASS.min)
    expect(s.setup.whole).toBeFalsy()
  }
})
