import { expect, test } from 'vitest'
import { blankApplication, type Application } from './applications'
import { resumeSteps } from './resumeSteps'

const app = (firm: string, patch: Partial<Application>): Application => ({
  ...blankApplication(firm, 'sa-2027'),
  id: firm,
  updated: 0,
  ...patch,
})
const goals = { interviewDate: '2026-12-01', bank: 'Evercore', weeklyGoal: 20 }

test('jobs being applied to first (soonest to close), then banks followed, the interview bank and the score', () => {
  const steps = resumeSteps(
    [
      app('Lazard', { starred: true, closes: '2026-11-02' }),
      app('Goldman Sachs', { stage: 'applied', closes: '2026-11-20' }),
      app('Moelis & Company', {
        stage: 'interested',
        closes: '2026-11-15',
        role: 'IB Summer Analyst',
      }),
      app('Evercore', { stage: 'rejected' }),
    ],
    goals,
    '/resume',
    '2026-10-29',
  )
  expect(steps.map((s) => s.title)).toEqual([
    'Tailor your resume for Moelis & Company',
    'Tailor your resume for Goldman Sachs',
    'Tailor your resume for Lazard',
    'Tailor your resume for Evercore',
    'Improve your resume score',
  ])
  expect(steps[0].detail).toBe('Interested · closes Nov 15')
  expect(steps[2].detail).toBe('Summer Analyst 2027 · closes Nov 2')
  expect(steps[3].detail).toBe('Your interview, Dec 1')
  expect(steps.every((s) => s.action.to === '/resume')).toBe(true)
})

test('with nothing to tailor for, the score is the one step', () => {
  const steps = resumeSteps([], { interviewDate: null, bank: '', weeklyGoal: 20 }, '/resume')
  expect(steps.map((s) => s.id)).toEqual(['resume:score'])
})
