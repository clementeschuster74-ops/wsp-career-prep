import { expect, test } from 'vitest'
import { usLocation } from './usLocations'

test('the tracker keeps US postings and drops those abroad', () => {
  const where = (location: string, title = 'Summer Analyst') => usLocation(location, title)
  for (const us of [
    'New York',
    'New York, NY',
    'New York New York United States',
    'WI-Milwaukee',
    'IN-Evansville',
    'Los Angeles, CA - Century City',
    'Washington, DC',
    'Bellevue, WA',
    // A US city that shares a name with one abroad stays in the US
    'Dublin, OH',
    'Manchester, NH',
    'Dublin, CA',
    'Paris, IL',
  ])
    expect(where(us)).toBe(us)
  for (const abroad of [
    'London, UK',
    'London',
    'EUR-London',
    'Mumbai (NESCO), India',
    'Chiyoda-ku Tokyo Japan',
    'Hong Kong  Hong Kong',
    'Luxembourg',
    'Toronto, Ontario, Canada',
    'Birmingham, United Kingdom',
    'Frankfurt, DE',
    'Mumbai, IN',
    'Toronto, CA',
    'Tel Aviv, IL',
  ])
    expect(where(abroad)).toBeNull()
  // Several places: only the US ones show
  expect(where('Atlanta, Georgia; London, UK')).toBe('Atlanta, Georgia')
  // No place to go by: the title decides, and an unknown place stays
  expect(where('2 Locations', 'Spring Insight Programme - London')).toBeNull()
  expect(where('2 Locations', 'Summer Analyst - New York')).toBe('2 Locations')
  expect(where('', 'Summer Analyst in our group')).toBe('')
})
