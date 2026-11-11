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
  // Each request leaves once the student model is built.
  await vi.waitFor(() => expect(resolves).toHaveLength(2))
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
  const finishes: ((value: unknown) => void)[] = []
  vi.stubGlobal('fetch', () => new Promise((resolve) => finishes.push(resolve)))
  const pending = buildPlan(
    planRequest(
      'Investment Banking',
      { interviewDate: '2099-11-20', bank: '', weeklyGoal: 20 },
      currentProgress(),
    ),
  )
  await vi.waitFor(() => expect(finishes).toHaveLength(1))
  resetProgress()
  finishes[0]({ ok: false })
  await pending
  expect(currentProgress().plan).toBeUndefined()
  const fresh = buildPlan(
    planRequest(
      'Investment Banking',
      { interviewDate: '2099-11-21', bank: '', weeklyGoal: 20 },
      currentProgress(),
    ),
  )
  await vi.waitFor(() => expect(finishes).toHaveLength(2))
  finishes[1]({ ok: false })
  await fresh
  expect(currentProgress().plan?.interviewDate).toBe('2099-11-21')
  vi.unstubAllGlobals()
})

// A plan with these questions and mocks in its one week, made at time 100.
const planOf = (questions: string[], mocks: ('behavioral' | 'technical' | 'final')[] = []) => ({
  role: 'Investment Banking',
  interviewDate: '2099-11-20',
  weeklyGoal: 20,
  start: '2099-11-01',
  createdAt: 100,
  by: 'rules' as const,
  summary: 'Plan',
  weeks: [{ focus: 'Accounting', sessions: [], questions, mocks }],
})

test('a mock is done once a finished mock of its kind is saved after the plan was made', async () => {
  const { weekItems, itemTitle, itemPath } = await import('./plan')
  const mock = (updatedAt: number, mix = 'behavioral', done = true, answers = 1) =>
    ({
      done,
      updatedAt,
      setup: { mix, topics: [], difficulty: 'standard', length: 'interview' },
      rounds: [{ turns: [], answers: Array.from({ length: answers }, () => ({ score: 6 })) }],
    }) as never
  const items = (mocks: Record<string, never>) =>
    weekItems(planOf([], ['behavioral', 'technical']), 0, {
      drills: {},
      sessions: {},
      mocks,
    } as never)
  expect(items({})).toEqual([
    { kind: 'mock', id: 'behavioral', done: false },
    { kind: 'mock', id: 'technical', done: false },
  ])
  // Before the plan, unfinished, or another kind: not done. After the plan, finished: done.
  expect(items({ a: mock(99), b: mock(200, 'behavioral', false) }).map((i) => i.done)).toEqual([
    false,
    false,
  ])
  expect(items({ a: mock(200) }).map((i) => i.done)).toEqual([true, false])
  // Ended before any answer: not done
  expect(items({ a: mock(200, 'behavioral', true, 0) }).map((i) => i.done)).toEqual([false, false])
  expect(itemTitle({ kind: 'mock', id: 'technical', done: false })).toBe('A technical mock')
  expect(itemPath({ kind: 'mock', id: 'technical', done: false })).toBe('/mock-interviews')
})

test('a plan is out of date when it lists a question that left the path, not when one is nailed', async () => {
  const { planRequest, planStale } = await import('./plan')
  const { currentProgress } = await import('./progress')
  const { TOPIC_QUESTIONS } = await import('./questionIndex')
  const { tierOf } = await import('./relevance')
  const role = 'Investment Banking'
  const req = planRequest(
    role,
    { interviewDate: '2099-11-20', bank: '', weeklyGoal: 20 },
    currentProgress(),
  )
  const [onPath] = req.questions
  const off = Object.values(TOPIC_QUESTIONS)
    .flat()
    .find((x) => tierOf(role, x) === 'other')!
  expect(planStale(planOf([onPath.number]), role)).toBe(false)
  expect(planStale(planOf([onPath.number, off.number]), role)).toBe(true)
  expect(planStale(planOf([]), role)).toBe(false)
})
