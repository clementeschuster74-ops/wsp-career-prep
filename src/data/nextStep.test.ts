import { renderHook } from '@testing-library/react'
import { afterEach, expect, test, vi } from 'vitest'
import { ROLES } from './curriculum'
import { learnerModel } from './learner'
import { askNextStep, requestBody } from './nextStep'
import { recordDrill, resetProgress, toggleStar, useProgress } from './progress'
import type { Goals } from '@/lib/goals'

const ROLE = ROLES[0]
const NO_DATE: Goals = { interviewDate: null, bank: '', weeklyGoal: 20 }
const ID = 'acc-statements-001'
const current = () => renderHook(() => useProgress()).result.current
// Steps as Home offers them: a stage's unfinished items
const steps = () =>
  ['a', 'b', 'c'].map((id) => ({
    id: `path:${id}`,
    title: `Item ${id}`,
    detail: 'Drill it',
    action: { label: 'Continue', to: `/questions/ACC-1?x=${id}` },
  }))
afterEach(() => resetProgress())

test('the learner summary is made of saved facts, newest first', () => {
  toggleStar(ID)
  recordDrill(ID, { verdict: 'almost', points: ['hit', 'missed'] })
  const p = current()
  const s = learnerModel(ROLE, p, NO_DATE)
  expect(s.recent.map((e) => e.did)).toEqual([
    expect.stringMatching(/^answered \S+ \(Accounting\), went Shaky$/),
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
  // A failed request (no key/503, offline, slow) is no pick and is not remembered, so it is asked again
  const third = requestBody(offered, { role: ROLE, more: 2 })
  const saved = localStorage.getItem('next-step-ai')
  const down = vi.fn(async () => ({ ok: false }))
  vi.stubGlobal('fetch', down)
  expect(await askNextStep(third)).toBeNull()
  expect(await askNextStep(third)).toBeNull()
  expect(down).toHaveBeenCalledTimes(2)
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => Promise.reject(new Error('offline'))),
  )
  expect(await askNextStep(third)).toBeNull()
  expect(localStorage.getItem('next-step-ai')).toBe(saved)
  // A server answer with no valid pick is remembered
  const fourth = requestBody(offered, { role: ROLE, more: 3 })
  const none = vi.fn(async () => ({
    ok: true,
    json: async () => ({ id: 'made-up', reason: 'Why.' }),
  }))
  vi.stubGlobal('fetch', none)
  expect(await askNextStep(fourth)).toBeNull()
  expect(await askNextStep(fourth)).toBeNull()
  expect(none).toHaveBeenCalledTimes(1)
})

test('a drill changes what the learner just did, not the cached pick', async () => {
  const offered = steps()
  const reply = vi.fn(async () => ({
    ok: true,
    json: async () => ({ id: offered[0].id, reason: 'Why.' }),
  }))
  vi.stubGlobal('fetch', reply)
  await askNextStep(requestBody(offered, { role: ROLE, today: '2026-11-08', recent: [] }))
  await askNextStep(
    requestBody(offered, { role: ROLE, today: '2026-11-09', recent: [{ did: 'x' }] }),
  )
  expect(reply).toHaveBeenCalledTimes(1)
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
