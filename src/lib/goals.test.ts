import { act, renderHook } from '@testing-library/react'
import { currentGoals, useGoals } from './goals'

const DEFAULT = { interviewDate: null, bank: '', weeklyGoal: 20 }
const OTHER_TAB = { interviewDate: '2026-12-01', bank: 'Evercore', weeklyGoal: 30 }
const changed = (key: string | null) => window.dispatchEvent(new StorageEvent('storage', { key }))

test('goals set in another tab apply here; a change to another key does not reload them', () => {
  const { result } = renderHook(() => useGoals())
  expect(result.current).toEqual(DEFAULT)
  localStorage.setItem('goals', JSON.stringify(OTHER_TAB))
  act(() => changed('role'))
  expect(currentGoals()).toEqual(DEFAULT)
  act(() => changed('goals'))
  expect(currentGoals()).toEqual(OTHER_TAB)
  expect(result.current).toEqual(OTHER_TAB)
})

test('clearing storage in another tab reloads the goals too', () => {
  localStorage.setItem('goals', JSON.stringify(OTHER_TAB))
  act(() => changed('goals'))
  localStorage.clear()
  act(() => changed(null))
  expect(currentGoals()).toEqual(DEFAULT)
})

test('a saved interview date that is not a real day is ignored', () => {
  localStorage.setItem('goals', JSON.stringify({ ...OTHER_TAB, interviewDate: '2026-02-30' }))
  act(() => changed('goals'))
  expect(currentGoals().interviewDate).toBeNull()
})
