import { afterEach, expect, test, vi } from 'vitest'
import { questionById } from '@/data/questions'
import { questionById as infoById } from '@/data/questionIndex'

const full = questionById('acc-statements-001')!
const info = infoById(full.id)!
const turn = {
  attempt: 1 as const,
  final: false,
  helped: false,
  history: [],
  answer: 'Synthetic answer',
}
afterEach(() => {
  vi.doUnmock('@/data/questions')
  vi.resetModules()
  vi.useRealTimers()
  vi.unstubAllGlobals()
})

test('metadata attempts send the unchanged full question and rubric', async () => {
  const fetch = vi.fn(async (_url: RequestInfo | URL, _init?: RequestInit) => ({ ok: false }))
  vi.stubGlobal('fetch', fetch)
  const { aiAttempt } = await import('./drillAI')
  await aiAttempt(info, turn)
  const body = JSON.parse(String(fetch.mock.calls[0][1]?.body))
  expect(body).toEqual({
    kind: 'attempt',
    question: { q: full.q, a: full.a, keyPoints: full.keyPoints },
    ...turn,
  })
})

test('an unavailable answer chunk returns the existing null scoring fallback', async () => {
  vi.doMock('@/data/questions', () => {
    throw new Error('Synthetic missing chunk')
  })
  const fetch = vi.fn()
  vi.stubGlobal('fetch', fetch)
  const { aiAttempt } = await import('./drillAI')
  expect(await aiAttempt(info, turn)).toBeNull()
  expect(fetch).not.toHaveBeenCalled()
})

test('the 25 second deadline includes loading and prevents late provider entry', async () => {
  let finish!: (value: { questionById: () => typeof full }) => void
  vi.doMock(
    '@/data/questions',
    () =>
      new Promise((resolve) => {
        finish = resolve
      }),
  )
  const fetch = vi.fn()
  vi.stubGlobal('fetch', fetch)
  const { aiAttempt } = await import('./drillAI')
  vi.useFakeTimers()
  const pending = aiAttempt(info, turn)
  await vi.advanceTimersByTimeAsync(25_000)
  expect(await pending).toBeNull()
  expect(fetch).not.toHaveBeenCalled()
  finish({ questionById: () => full })
  await vi.dynamicImportSettled()
  expect(fetch).not.toHaveBeenCalled()
  expect(vi.getTimerCount()).toBe(0)
})

test('loading uses the request budget and preserves cancellation before provider entry', async () => {
  let finish!: (value: { questionById: () => typeof full }) => void
  vi.doMock(
    '@/data/questions',
    () =>
      new Promise((resolve) => {
        finish = resolve
      }),
  )
  let signal: AbortSignal | undefined
  const fetch = vi.fn((_url: RequestInfo | URL, init?: RequestInit) => {
    signal = init?.signal ?? undefined
    return new Promise((_, reject) =>
      signal?.addEventListener('abort', () => reject(new DOMException('Aborted', 'AbortError'))),
    )
  })
  vi.stubGlobal('fetch', fetch)
  const { aiAttempt } = await import('./drillAI')
  vi.useFakeTimers()
  const pending = aiAttempt(info, turn)
  await vi.advanceTimersByTimeAsync(20_000)
  finish({ questionById: () => full })
  await vi.dynamicImportSettled()
  expect(fetch).toHaveBeenCalledTimes(1)
  await vi.advanceTimersByTimeAsync(5_000)
  expect(await pending).toBeNull()
  expect(signal?.aborted).toBe(true)
  expect(vi.getTimerCount()).toBe(0)
})

test('a reset during answer loading never starts a paid attempt', async () => {
  let finish!: (value: { questionById: () => typeof full }) => void
  vi.doMock(
    '@/data/questions',
    () =>
      new Promise((resolve) => {
        finish = resolve
      }),
  )
  const fetch = vi.fn()
  vi.stubGlobal('fetch', fetch)
  const { aiAttempt } = await import('./drillAI')
  let valid = true
  const pending = aiAttempt(info, turn, () => valid)
  await vi.waitFor(() => expect(finish).toBeTypeOf('function'))
  valid = false
  finish({ questionById: () => full })
  expect(await pending).toBeNull()
  expect(fetch).not.toHaveBeenCalled()
})
