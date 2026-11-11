import { expect, test } from 'vitest'
import { calculateLbo, caseFor, levelOf, nextCaseId, parseDraft, parseEstimate } from './paperLbo'

test('every seed makes a case: Foundation lands on quarter turns, Advanced stays plausible', () => {
  for (let seed = 1; seed <= 500; seed++) {
    const foundation = calculateLbo(caseFor(`foundation-${seed}`)!)!
    expect(Number.isInteger(foundation.moic * 4) && foundation.moic >= 1.25).toBe(true)
    const advanced = caseFor(`advanced-${seed}`)!
    const r = calculateLbo(advanced)!
    expect(r.moic).toBeGreaterThanOrEqual(1.3)
    expect(r.moic).toBeLessThanOrEqual(4.5)
    expect(advanced.growthPercent! > 0 && advanced.feePercent! > 0).toBe(true)
  }
  // The same seed reopens the same case
  expect(caseFor('advanced-42')).toEqual(caseFor('advanced-42'))
})

test('Advanced: fees are paid with equity and EBITDA compounds to exit', () => {
  const r = calculateLbo({
    id: 'x',
    ebitda: 100,
    entryMultiple: 10,
    debtPercent: 60,
    years: 5,
    repaymentPercent: 50,
    exitMultiple: 10,
    growthPercent: 10,
    feePercent: 2,
  })!
  expect(r.entryEquity).toBe(420) // 1,000 + 20 − 600
  expect(r.exitEbitda).toBeCloseTo(161.05, 2)
  expect(r.exitEquity).toBeCloseTo(1310.51, 2) // 1,610.51 − 300
})

test('levels, next cases and saved drafts', () => {
  expect(levelOf('baseline')).toBe('standard')
  expect(levelOf(nextCaseId('advanced'))).toBe('advanced')
  expect(nextCaseId('standard', 'two-year-square')).toBe('baseline')
  const saved = (caseId: string) =>
    JSON.stringify({
      schemaVersion: 1,
      caseRevision: 1,
      caseId,
      moicInput: '2',
      irrInput: '',
      answerLocale: 'en',
      status: 'draft',
    })
  expect(parseDraft(saved('foundation-7'))?.caseId).toBe('foundation-7')
  expect(parseDraft(saved('nonsense'))).toBeNull()
  expect(parseEstimate('2.5x', 'moic')).toBe(2.5)
  expect(parseEstimate('15%', 'irr')).toBe(15)
  expect(parseEstimate('-', 'irr')).toBeNull()
  expect(parseEstimate('\u22125%', 'irr')).toBe(-5)
  expect(parseEstimate('2,5x', 'moic')).toBe(2.5)
  expect(parseEstimate('-12,5', 'irr')).toBe(-12.5)
  expect(parseEstimate('1,2,3', 'moic')).toBeNull()
  expect(parseEstimate('1,000x', 'moic')).toBeNull()
})
