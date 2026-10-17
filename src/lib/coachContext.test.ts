import { afterEach, expect, test } from 'vitest'
import { loadDemoProgress } from '@/data/demo'
import { recordDrill, resetProgress, toggleStar, toggleTag } from '@/data/progress'
import { coachContext, MAX_CONTEXT } from './coachContext'
import { setGoals } from './goals'
import { setLearner } from './learner'
import { currentRole } from './role'

afterEach(() => {
  resetProgress()
  setGoals({ interviewDate: null, bank: '', weeklyGoal: 20 })
  setLearner({ name: '', declined: false })
})

const read = () =>
  JSON.parse(coachContext()) as Record<string, unknown> & {
    markedWeak: { number: string; question: string; lastDrill?: string }[]
    lowestScores: { number: string }[]
    notPracticedYet: { number: string }[]
  }

test('a new student: nothing invented, but real unpracticed questions to start from', () => {
  const c = read()
  expect(c).toMatchObject({ name: null, bank: null, interviewDate: null, studyPlan: null })
  expect(c.markedWeak).toEqual([])
  expect(c.lowestScores).toEqual([])
  expect(c.starred).toEqual([])
  expect(c.notPracticedYet.length).toBeGreaterThan(0)
  expect(c.notPracticedYet[0].number).toMatch(/^[A-Z]+-\d+$/)
})

test('weak marks, scores, stars and goals come through, within the size cap', () => {
  setLearner({ name: 'Alex', declined: false })
  setGoals({ interviewDate: '2099-01-15', bank: 'Evercore', weeklyGoal: 30 })
  toggleTag('ev-bridge-001', 'weak')
  toggleStar('ev-bridge-001')
  recordDrill('ev-bridge-001', { verdict: 'needs-work', points: ['missed', 'hit'] })
  recordDrill('acc-statements-001', { verdict: 'needs-work', points: ['missed', 'missed', 'hit'] })
  const text = coachContext()
  expect(text.length).toBeLessThanOrEqual(MAX_CONTEXT)
  const c = read()
  expect(c).toMatchObject({
    name: 'Alex',
    bank: 'Evercore',
    interviewDate: '2099-01-15',
    weeklyGoal: 30,
  })
  expect(c.markedWeak).toEqual([
    expect.objectContaining({
      number: 'EV-1',
      lastDrill: 'Shaky',
      question: expect.stringContaining('enterprise value'),
    }),
  ])
  expect(c.lowestScores.map((x) => x.number)).not.toContain('EV-1')
  expect(c.lowestScores).toHaveLength(1)
  expect(c.starred).toEqual(['EV-1'])
})

test('a student with a lot done still gets complete JSON within the cap', () => {
  loadDemoProgress(currentRole())
  const text = coachContext()
  expect(text.length).toBeLessThanOrEqual(MAX_CONTEXT)
  expect(JSON.parse(text)).toMatchObject({ level: expect.any(String), path: expect.any(Object) })
})
