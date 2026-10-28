import { describe, expect, it } from 'vitest'
import { programName } from './programName'

// Titles as the banks' feeds write them (October 2026), and what the tracker shows.
const CASES: [string, string][] = [
  [
    'Banking, Investment Banking - Financial Institution Group (FIG), Summer Analyst, London, United Kingdom 2027',
    'Summer Analyst · FIG · London',
  ],
  ['2028 Investment Banking Summer Analyst', 'Summer Analyst'],
  ['2028 Summer Analyst (New York)', 'Summer Analyst · New York'],
  ['LionTree - 2028 US Advisory Summer Analyst - NY', 'Summer Analyst · New York'],
  ['Investment Banking, Full-Time Analyst, Dubai, UAE 2027', 'Full-Time Analyst · Dubai'],
  [
    'Banking, Investment Banking, Real Estate, Summer Analyst, London, United Kingdom 2027',
    'Summer Analyst · Real Estate · London',
  ],
  [
    'Banking - Investment Banking, Summer Associate, San Francisco Healthcare (North America – 2027)',
    'Summer Associate · Healthcare · San Francisco',
  ],
  [
    '2027 | EMEA | Paris | Investment Banking, Classic, Consumer Retail Group | Seasonal/Off Cycle Internship',
    'Off-cycle Intern · Consumer Retail · Paris',
  ],
  [
    '2027 Investment Banking Off-Cycle Internship (Frankfurt or Munich)',
    'Off-cycle Intern · Frankfurt / Munich',
  ],
  [
    'Global Investment Banking – 2027 M&A Internship (April - June ), Frankfurt',
    'Internship · M&A · Frankfurt',
  ],
  [
    '2028 Summer Financial Analyst - Financial Restructuring (Class of 2029) - New York',
    'Summer Analyst · Restructuring · New York',
  ],
  ['2027 | Americas | Santiago | Investment Banking | Summer Analyst', 'Summer Analyst · Santiago'],
  [
    'Banking - Investment Banking, Summer Analyst, Korea, Republic of – APAC, 2027',
    'Summer Analyst',
  ],
  [
    'Banking - Investment Banking, LATAM Full-Time Analyst - NEW YORK, US 2027',
    'Full-Time Analyst · New York',
  ],
  ['2027 Investment Banking Internship Program (Mexico City)', 'Internship · Mexico City'],
  ['2027 Spring Insight Week - Corporate Finance', 'Spring Insight Week'],
  ['Mizuho | Greenhill - Investment Banking Internship 2027 (Stockholm)', 'Internship · Stockholm'],
]

describe('programName', () => {
  it.each(CASES)('%s', (title, short) => expect(programName(title)).toBe(short))

  it('shows an unrecognized title as written, without the year', () => {
    expect(programName('2027 Investment Banking Full-Time MBA Associate')).toBe(
      'Investment Banking Full-Time MBA Associate',
    )
    expect(programName('2027')).toBe('2027')
  })
})
