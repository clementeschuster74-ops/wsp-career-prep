import { waitFor } from '@testing-library/react'
import { expect, test } from 'vitest'
import { saveGoals } from './plan'
import { selectTest } from './placement'
import { resetProgress, savePlacement } from './progress'

// The welcome screen's date step and This week save goals the same way: a new date rebuilds the
// study plan from a finished placement test, so Progress keeps showing one.
test('saving a new interview date rebuilds the plan for it', async () => {
  resetProgress()
  const role = 'Investment Banking'
  savePlacement(() => ({
    role,
    items: selectTest(role, {}),
    startedAt: Date.now() - 1000,
    finishedAt: Date.now(),
    byRules: 0,
  }))
  const progress = () => JSON.parse(localStorage.getItem('question-progress')!)
  const goals = { interviewDate: null, bank: '', weeklyGoal: 20 }
  saveGoals(goals, { ...goals, interviewDate: '2099-11-20' }, role, progress())
  expect(JSON.parse(localStorage.getItem('goals')!).interviewDate).toBe('2099-11-20')
  await waitFor(() => expect(progress().plan?.interviewDate).toBe('2099-11-20'), { timeout: 5000 })
  resetProgress()
})
