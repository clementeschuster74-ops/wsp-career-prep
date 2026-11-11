import { keywords } from './matching'

test('plurals fold to the singular: only x, sh, ch and ss lose "es"', () => {
  expect(keywords('cases taxes matches classes multiples')).toEqual([
    'case',
    'tax',
    'match',
    'class',
    'multiple',
  ])
})
