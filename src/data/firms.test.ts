import { FIRM_GROUPS, firmKey, listedFirm } from './firms'

test('no bank is listed twice, so every name has one tier', () => {
  const keys = FIRM_GROUPS.flatMap((g) => g.firms.map(firmKey))
  expect(new Set(keys).size).toBe(keys.length)
})

test('the owner placed these banks', () => {
  const tier = (name: string) => listedFirm(name)?.group
  expect(['Raine Group', 'LionTree'].map(tier)).toEqual(['elite-boutique', 'elite-boutique'])
  expect(['Rothschild & Co', 'FT Partners', 'Wells Fargo', 'Jefferies'].map(tier)).toEqual([
    'middle-market',
    'middle-market',
    'middle-market',
    'middle-market',
  ])
  expect(
    ['Brown Gibbons Lang & Company', 'Huntington Capital Markets', 'PNC Capital Markets'].map(tier),
  ).toEqual(['regional', 'regional', 'regional'])
})
