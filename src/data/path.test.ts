import { afterEach, expect, test } from 'vitest'
import { ROLES } from './curriculum'
import { loadDemoProgress } from './demo'
import { currentStage, stageItems, stages, standing, type Stage } from './path'
import { resetProgress, type DrillRecord, type Progress } from './progress'
import { readiness, reportCard } from './readiness'

afterEach(() => resetProgress())

// Read back what was stored, as the app would on its next load.
const stored = (): Progress => JSON.parse(localStorage.getItem('question-progress') ?? '{}')
const IB = 'Investment Banking'

test('a fresh start is on Your Story, with nothing done', () => {
  resetProgress()
  const p = stored()
  const path = stages(readiness(IB, p), p.drills)
  expect(path.map((s) => s.id)).toEqual(['story', 'core', 'depth', 'stories', 'mocks'])
  expect(path.every((s) => !s.done && s.fill === 0)).toBe(true)
  expect(currentStage(path)?.id).toBe('story')
})

test('the path in words follows the stages done, none to all five', () => {
  const path = (done: number) => Array.from({ length: 5 }, (_, i) => ({ done: i < done }) as Stage)
  expect(standing(path(0))).toBe('Just getting started')
  expect(standing(path(1))).toBe('Off to a good start')
  expect(standing(path(4))).toBe('Almost ready')
  expect(standing(path(5))).toBe('Interview ready')
})

test.each(ROLES)('the stages split the readiness rule exactly (%s)', (role) => {
  loadDemoProgress(role)
  const p = stored()
  const r = readiness(role, p)
  const path = stages(r, p.drills)
  const by = Object.fromEntries(path.map((s) => [s.id, s]))
  expect(by.core.done && by.depth.done).toBe(r.technical.done)
  expect(by.story.done && by.stories.done && by.mocks.done).toBe(
    r.behavioral.done === r.behavioral.total,
  )
  expect(path.every((s) => s.done)).toBe(r.ready)
  expect(path.every((s) => s.fill >= 0 && s.fill <= 1)).toBe(true)
})

test('every always- and often-asked question nailed: both technical stages done', () => {
  resetProgress()
  const nailed: DrillRecord = {
    verdict: 'ready',
    at: 1,
    attempts: [{ at: 1, verdict: 'ready', points: ['hit', 'hit', 'hit'] }],
  }
  const drills = Object.fromEntries(
    reportCard(IB, {})
      .topics.flatMap((t) => [...t.always, ...t.usually])
      .map((x) => [x.id, nailed]),
  )
  const p = { ...stored(), drills }
  const r = readiness(IB, p)
  const by = Object.fromEntries(stages(r, drills).map((s) => [s.id, s]))
  expect(by.core.done && by.depth.done).toBe(true)
  expect(r.technical.done).toBe(true)
  // Statuses say bands, never numbers
  expect(by.depth.status).toMatch(/average Nailed It$/)
})

test.each(ROLES)(
  'the Depth checklist adds up to the stage: every row done is the stage done (%s)',
  (role) => {
    loadDemoProgress(role)
    const p = stored()
    const r = readiness(role, p)
    const depth = stages(r, p.drills).find((s) => s.id === 'depth')!
    const rows = stageItems('depth', r, p.drills)
    expect(rows.at(-1)?.id).toBe('depth:average')
    expect(rows.every((x) => x.done)).toBe(depth.done)
  },
)
