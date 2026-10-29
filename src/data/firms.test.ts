import { FIRM_GROUPS, firmKey, listedFirm } from './firms'

test('no bank is listed twice, so every name has one tier', () => {
  const keys = FIRM_GROUPS.flatMap((g) => g.firms.map(firmKey))
  expect(new Set(keys).size).toBe(keys.length)
})

test('the owner placed these banks', () => {
  const tier = (name: string) => listedFirm(name)?.group
  expect(['Raine Group', 'LionTree'].map(tier)).toEqual(['elite-boutique', 'elite-boutique'])
  expect(
    ['Ardea Partners', 'Rothschild & Co', 'FT Partners', 'Wells Fargo', 'Jefferies'].map(tier),
  ).toEqual(Array(5).fill('middle-market'))
  expect(
    ['Brown Gibbons Lang & Company', 'Huntington Capital Markets', 'PNC Capital Markets'].map(tier),
  ).toEqual(['regional', 'regional', 'regional'])
})

test('each tier leads with its strongest bank', () => {
  expect(FIRM_GROUPS.map((g) => g.firms[0])).toEqual([
    'Goldman Sachs',
    'Centerview Partners',
    'Jefferies',
    'Truist Securities',
  ])
})
