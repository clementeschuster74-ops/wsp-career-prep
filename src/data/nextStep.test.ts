import { renderHook } from '@testing-library/react'
import { afterEach, expect, test, vi } from 'vitest'
import { ROLES } from './curriculum'
import { askNextStep, learnerSummary, nextSteps, requestBody } from './nextStep'
import {
  recordDrill,
  resetProgress,
  saveSet,
  toggleInSet,
  toggleStar,
  toggleTag,
  useProgress,
} from './progress'
import { questionById } from './questions'
import type { Goals } from '@/lib/goals'
import { reportCard } from './readiness'

const ROLE = ROLES[0]
const NO_DATE: Goals = { interviewDate: null, bank: '', weeklyGoal: 20 }
const ID = 'acc-statements-001'
const current = () => renderHook(() => useProgress()).result.current
const steps = (goals = NO_DATE, weak = {}) => {
  const p = current()
  return nextSteps(reportCard(ROLE, 'focused', p.drills), p, ROLE, goals, weak)
}

afterEach(() => resetProgress())

test('every step is real and routable, the rules’ pick first, ids unique', () => {
  const fresh = steps()
  expect(fresh[0]).toMatchObject({
    id: expect.stringMatching(/^topic:/),
    action: { label: 'Start drill' },
  })
  expect(fresh.at(-1)!.id).toBe('mock:new')
  // An interview date ahead and no test yet: the placement test comes first
  const date = new Date(Date.now() + 30 * 86_400_000).toISOString().slice(0, 10)
  expect(steps({ interviewDate: date, bank: '', weeklyGoal: 20 })[0].id).toBe('placement')

  // After the mock interview: weak spots' sessions, questions marked Weak, the newest sets
  const lesson = questionById(ID).lesson
  toggleTag(ID, 'weak')
  const set = saveSet({ name: 'Tonight' })
  toggleInSet(set.id, ID)
  saveSet({ name: 'Empty' })
  const more = steps(NO_DATE, { [lesson]: ['Accruals'] })
  const ids = more.map((s) => s.id)
  expect(ids.slice(ids.indexOf('mock:new') + 1)).toEqual([
    `weak:${lesson}`,
    'tagged:weak',
    `set:${set.id}`,
  ])
  expect(new Set(ids).size).toBe(ids.length)
  expect(more.every((s) => s.action.to.startsWith('/'))).toBe(true)
  expect(more[0]).toEqual(fresh[0])
})

test('the learner summary is made of saved facts, newest first', () => {
  toggleStar(ID)
  recordDrill(ID, { verdict: 'almost', points: ['hit', 'missed'] })
  const p = current()
  const s = learnerSummary(reportCard(ROLE, 'focused', p.drills), p, ROLE, NO_DATE)
  expect(s.recent.map((e) => e.did)).toEqual([
    expect.stringMatching(/^answered \S+ \(Accounting\), scored \d+\/10$/),
    expect.stringMatching(/^starred \S+$/),
  ])
  expect(s).toMatchObject({ role: ROLE, interviewDate: null, placementTest: 'not taken' })
})

test('the AI’s pick is kept only if it names an offered step, and is cached', async () => {
  const offered = steps()
  const body = requestBody(offered, { role: ROLE })
  const reply = vi.fn(async () => ({
    ok: true,
    json: async () => ({ id: offered[1].id, reason: 'Why.' }),
  }))
  vi.stubGlobal('fetch', reply)
  expect(await askNextStep(body)).toEqual({ id: offered[1].id, reason: 'Why.' })
  expect(await askNextStep(body)).toEqual({ id: offered[1].id, reason: 'Why.' })
  expect(reply).toHaveBeenCalledTimes(1)

  // A changed request asks again; an id that wasn't offered is no pick
  const other = requestBody(offered, { role: ROLE, more: 1 })
  reply.mockResolvedValueOnce({ ok: true, json: async () => ({ id: 'made-up', reason: 'Why.' }) })
  expect(await askNextStep(other)).toBeNull()
  // No key (503): no pick, and it isn't asked again right away
  const third = requestBody(offered, { role: ROLE, more: 2 })
  const down = vi.fn(async () => ({ ok: false }))
  vi.stubGlobal('fetch', down)
  expect(await askNextStep(third)).toBeNull()
  expect(await askNextStep(third)).toBeNull()
  expect(down).toHaveBeenCalledTimes(1)
})

test('corrupt or future-dated cached picks are rejected instead of bypassing response checks', async () => {
  const offered = steps(),
    body = requestBody(offered, { synthetic: true })
  const hash = [...body]
    .reduce((h, c) => Math.imul(h ^ c.charCodeAt(0), 16777619) >>> 0, 2166136261)
    .toString(36)
  const fetcher = vi.fn(async () => ({ ok: false }))
  vi.stubGlobal('fetch', fetcher)
  for (const pick of [
    { id: offered[0].id, reason: 42 },
    { id: 'invented', reason: 'Why.' },
    [],
    { id: offered[0].id, reason: 'Why.' },
  ]) {
    localStorage.setItem(
      'next-step-ai',
      JSON.stringify({ key: hash, at: Date.now() + 100_000, pick }),
    )
    expect(await askNextStep(body)).toBeNull()
  }
  expect(fetcher).toHaveBeenCalledTimes(4)
  vi.unstubAllGlobals()
})
