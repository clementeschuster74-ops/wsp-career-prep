import { afterEach, beforeEach, expect, test, vi } from 'vitest'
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
// Each test starts without the full questions loaded, as a page does before its answer chunk.
beforeEach(() => vi.resetModules())
afterEach(() => {
  vi.doUnmock('@/data/questions')
  vi.resetModules()
  vi.useRealTimers()
  vi.unstubAllGlobals()
})

test('metadata attempts send the unchanged full question, rubric and answer framework', async () => {
  const fetch = vi.fn(async (_url: RequestInfo | URL, _init?: RequestInit) => ({ ok: false }))
  vi.stubGlobal('fetch', fetch)
  const { aiAttempt } = await import('./drillAI')
  await aiAttempt(info, turn)
  expect(full.framework?.length).toBeGreaterThan(0)
  const body = JSON.parse(String(fetch.mock.calls[0][1]?.body))
  expect(body).toEqual({
    kind: 'attempt',
    question: { q: full.q, a: full.a, keyPoints: full.keyPoints, framework: full.framework },
    ...turn,
    // The student model goes with every drill call (data/learner.ts).
    learner: expect.objectContaining({ role: 'Investment Banking' }),
  })
})

test("a merged note longer than the server's limit is cut only in what is sent", async () => {
  const note = 'n'.repeat(20_000)
  vi.doMock('@/data/progress', async (original) => ({
    ...(await original<typeof import('@/data/progress')>()),
    noteOf: () => note,
  }))
  const fetch = vi.fn(async (_url: RequestInfo | URL, _init?: RequestInit) => ({ ok: false }))
  vi.stubGlobal('fetch', fetch)
  const { aiAttempt } = await import('./drillAI')
  await aiAttempt(info, turn)
  vi.doUnmock('@/data/progress')
  expect(JSON.parse(String(fetch.mock.calls[0][1]?.body)).question.note).toBe(note.slice(0, 16_000))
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

test('mock interview turns from metadata send the unchanged full question', async () => {
  const fetch = vi.fn(async (_url: RequestInfo | URL, _init?: RequestInit) => ({ ok: false }))
  vi.stubGlobal('fetch', fetch)
  const { aiInterviewAnswer, aiInterviewFollowUp } = await import('./interviewAI')
  const answer = { followUps: true, last: false, history: [], answer: 'Synthetic answer' }
  const followUp = { last: true, history: [], answer: 'Synthetic follow-up' }
  await aiInterviewAnswer('Investment Banking', info, answer)
  await aiInterviewFollowUp('Investment Banking', info, followUp)
  // The interviewer judges delivery against the answer framework, as a drill does
  expect(full.framework?.length).toBeGreaterThan(0)
  const question = {
    q: full.q,
    a: full.a,
    keyPoints: full.keyPoints,
    framework: full.framework,
  }
  // The answer turn carries the student model; the follow-up scoring turn doesn't need it.
  expect(fetch.mock.calls.map(([, init]) => JSON.parse(String(init?.body)))).toEqual([
    {
      kind: 'answer',
      role: 'Investment Banking',
      question,
      ...answer,
      learner: expect.objectContaining({ role: 'Investment Banking' }),
    },
    { kind: 'followup', role: 'Investment Banking', question, ...followUp },
  ])
})

test('a mock interview turn without its answer chunk keeps the rule-based fallback', async () => {
  vi.doMock('@/data/questions', () => {
    throw new Error('Synthetic missing chunk')
  })
  const fetch = vi.fn()
  vi.stubGlobal('fetch', fetch)
  const { aiInterviewAnswer } = await import('./interviewAI')
  const turn = { followUps: false, last: true, history: [], answer: 'Synthetic answer' }
  expect(await aiInterviewAnswer('Investment Banking', info, turn)).toBeNull()
  expect(fetch).not.toHaveBeenCalled()
})

test('once the full questions have loaded, a metadata attempt starts its request at once', async () => {
  const fetch = vi.fn(async (_url: RequestInfo | URL, _init?: RequestInit) => ({ ok: false }))
  vi.stubGlobal('fetch', fetch)
  const { aiAttempt } = await import('./drillAI')
  const first = aiAttempt(info, turn)
  expect(fetch).not.toHaveBeenCalled()
  await first
  const second = aiAttempt(info, turn)
  // Only the student model is awaited now, not the answer chunk.
  await vi.waitFor(() => expect(fetch).toHaveBeenCalledTimes(2))
  await second
  expect(fetch.mock.calls[1][1]?.body).toBe(fetch.mock.calls[0][1]?.body)
})

test.each(['answer', 'follow-up'])(
  'a reset during answer loading never starts a paid mock interview %s',
  async (kind) => {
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
    const { aiInterviewAnswer, aiInterviewFollowUp } = await import('./interviewAI')
    let valid = true
    const history: { from: 'coach' | 'student'; text: string }[] = []
    const pending =
      kind === 'answer'
        ? aiInterviewAnswer(
            'Investment Banking',
            info,
            { followUps: true, last: false, history, answer: 'Synthetic answer' },
            () => valid,
          )
        : aiInterviewFollowUp(
            'Investment Banking',
            info,
            { last: true, history, answer: 'Synthetic follow-up' },
            () => valid,
          )
    await vi.waitFor(() => expect(finish).toBeTypeOf('function'))
    valid = false
    finish({ questionById: () => full })
    expect(await pending).toBeNull()
    expect(fetch).not.toHaveBeenCalled()
  },
)

test('an attempt made while an earlier one loads the answers starts its request after it', async () => {
  let release!: () => void
  const gate = new Promise<void>((resolve) => (release = resolve))
  let evaluated = false
  // The full questions have run, but the earlier attempt's import() has not resolved yet.
  vi.doMock('@/data/questions', async (importOriginal) => {
    const mod = await importOriginal()
    evaluated = true
    await gate
    return mod
  })
  const fetch = vi.fn(async (_url: RequestInfo | URL, _init?: RequestInit) => ({ ok: false }))
  vi.stubGlobal('fetch', fetch)
  const { aiAttempt } = await import('./drillAI')
  const first = aiAttempt(info, { ...turn, answer: 'First answer' })
  await vi.waitFor(() => expect(evaluated).toBe(true))
  const second = aiAttempt(infoById('acc-statements-002')!, { ...turn, answer: 'Second answer' })
  release()
  await Promise.all([first, second])
  expect(fetch.mock.calls.map(([, init]) => JSON.parse(String(init?.body)).answer)).toEqual([
    'First answer',
    'Second answer',
  ])
})

test('once the full questions have loaded, a reset still prevents the paid attempt', async () => {
  const fetch = vi.fn(async (_url: RequestInfo | URL, _init?: RequestInit) => ({ ok: false }))
  vi.stubGlobal('fetch', fetch)
  const { aiAttempt } = await import('./drillAI')
  await import('@/data/questions')
  expect(await aiAttempt(info, turn, () => false)).toBeNull()
  expect(fetch).not.toHaveBeenCalled()
})
