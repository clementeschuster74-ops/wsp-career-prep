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

test('a superseded plan cannot overwrite the latest request or clear its building state', async () => {
  const { buildPlan, planRequest, usePlanBuilding } = await import('./plan')
  const { currentProgress } = await import('./progress')
  const { act, renderHook } = await import('@testing-library/react')
  const resolves: ((reply: unknown) => void)[] = []
  vi.stubGlobal(
    'fetch',
    vi.fn(() => new Promise((resolve) => resolves.push(resolve))),
  )
  const role = 'Investment Banking'
  const req = planRequest(
    role,
    { interviewDate: '2099-11-20', bank: '', weeklyGoal: 20 },
    currentProgress(),
  )
  const state = renderHook(() => usePlanBuilding())
  let first!: Promise<unknown>, last!: Promise<unknown>
  act(() => {
    first = buildPlan(req)
    last = buildPlan({ ...req, interviewDate: '2099-11-21' })
  })
  await act(async () => {
    resolves[0]({ ok: false })
    await first
  })
  expect(state.result.current).toBe(true)
  await act(async () => {
    resolves[1]({ ok: false })
    await last
  })
  expect(state.result.current).toBe(false)
  expect(currentProgress().plan?.interviewDate).toBe('2099-11-21')
  vi.unstubAllGlobals()
  state.unmount()
  resetProgress()
})

test('reset wins over an in-flight plan build', async () => {
  const { buildPlan, planRequest } = await import('./plan')
  const { currentProgress } = await import('./progress')
  let finish!: (value: unknown) => void
  vi.stubGlobal(
    'fetch',
    () =>
      new Promise((resolve) => {
        finish = resolve
      }),
  )
  const pending = buildPlan(
    planRequest(
      'Investment Banking',
      { interviewDate: '2099-11-20', bank: '', weeklyGoal: 20 },
      currentProgress(),
    ),
  )
  resetProgress()
  finish({ ok: false })
  await pending
  expect(currentProgress().plan).toBeUndefined()
  const fresh = buildPlan(
    planRequest(
      'Investment Banking',
      { interviewDate: '2099-11-21', bank: '', weeklyGoal: 20 },
      currentProgress(),
    ),
  )
  finish({ ok: false })
  await fresh
  expect(currentProgress().plan?.interviewDate).toBe('2099-11-21')
  vi.unstubAllGlobals()
})
