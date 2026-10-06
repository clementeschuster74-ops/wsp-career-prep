import { afterEach, expect, test } from 'vitest'
import { loadDemoProgress } from './demo'
import { resetProgress } from './progress'
import { reportCard } from './readiness'
import { ROLES } from './curriculum'

afterEach(() => resetProgress())

// Read back what was stored, as the app would on its next load.
const stored = () => JSON.parse(localStorage.getItem('question-progress') ?? '{}')

test.each(ROLES)('demo progress for %s shows every Report Card state', (role) => {
  loadDemoProgress(role)
  const p = stored()
  const [first, second, third, fourth] = reportCard(role, p.drills).topics.filter((t) => t.graded)
  expect(first.done).toBe(true)
  expect(second.level).toBe('Associate')
  expect(second.toGoal.more).toBeGreaterThan(0)
  expect(third.toGoal.more).toBe(0)
  expect(third.toGoal.needsStrength).toBe(true)
  expect(third.low.length).toBeGreaterThan(0)
  expect(fourth.practiced).toBe(2)
  // and the rest of the app has something to show
  expect(Object.keys(p.starred).length).toBeGreaterThan(0)
  expect(Object.keys(p.mocks)).toEqual(['demo-mock'])
  expect(Object.keys(p.conversations).length).toBeGreaterThan(0)
})
