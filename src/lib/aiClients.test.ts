import { afterEach, expect, test, vi } from 'vitest'
import { aiAttempt, aiChat, aiExplain } from './drillAI'
import { aiSession } from './sessionAI'
import {
  aiCoordinator,
  aiInterviewAnswer,
  aiInterviewFollowUp,
  aiInterviewSummary,
} from './interviewAI'
import { questionById } from '@/data/questions'
import { syllabusFor } from '@/data/syllabus'

const question = questionById('acc-statements-001')!
const turn = {
  attempt: 1 as const,
  final: false,
  helped: false,
  history: [],
  answer: 'Synthetic answer',
  last: false,
  followUps: false,
}
const syllabus = syllabusFor('acc-fs-3')
const session = {
  lesson: { title: '', intro: '' },
  syllabus,
  status: {},
  current: null,
  focus: null,
  record: [],
  fromDrill: null,
  history: [],
  text: '',
}
const coordinator = {
  message: '',
  answering: null,
  role: 'Investment Banking',
  setup: {},
  roles: ['Investment Banking'],
  topics: ['Accounting'],
  lists: { 'needs-work': 0, starred: 0, 'not-tried': 0 },
  history: [],
}
const reply = (value: unknown) =>
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: true, json: async () => value })),
  )
afterEach(() => {
  vi.unstubAllGlobals()
  localStorage.removeItem('wsp-owner-key')
})

test('every AI boundary rejects malformed and error-shaped successful replies', async () => {
  const calls = [
    () => aiAttempt(question, turn),
    () => aiChat(question, [], [], ''),
    () => aiExplain(question, []),
    () => aiSession(session),
    () => aiInterviewAnswer('Investment Banking', question, turn),
    () => aiInterviewFollowUp('Investment Banking', question, turn),
    () => aiInterviewSummary('Investment Banking', []),
    () => aiCoordinator(coordinator),
  ]
  for (const malformed of [
    null,
    [],
    {},
    { error: 'unavailable' },
    { reply: 42 },
    { reply: 'x', current: 'invented', updates: [] },
  ]) {
    reply(malformed)
    for (const call of calls) expect(await call()).toBeNull()
  }
})

test('session rejects invented concepts and statuses, accepts an explicit focus outside syllabus', async () => {
  const valid = {
    reply: 'Synthetic reply',
    current: syllabus[0].id,
    updates: [{ concept: syllabus[0].id, status: 'understood' }],
  }
  reply(valid)
  expect(await aiSession(session)).toEqual(valid)
  for (const update of [
    { concept: 'invented', status: 'understood' },
    { concept: syllabus[0].id, status: 'mastered' },
  ]) {
    reply({ ...valid, updates: [update] })
    expect(await aiSession(session)).toBeNull()
  }
  reply({ ...valid, current: 'focus', updates: [{ concept: 'focus', status: 'shaky' }] })
  expect(
    await aiSession({ ...session, focus: { id: 'focus', title: 'Focus', goal: 'Synthetic' } }),
  ).not.toBeNull()
})

test('score cardinality and enum violations cannot reach progress', async () => {
  const results = (question.keyPoints ?? []).filter((p) => !/^Watch out:/i.test(p)).map(() => 'hit')
  const valid = {
    quality: 'strong',
    results,
    notes: results.map(() => ''),
    fell_into_trap: false,
    takeaway: '',
    missed: [],
    delivery: 'pass',
    delivery_note: 'You led with the answer.',
    reply: 'Good.',
  }
  reply(valid)
  expect(await aiAttempt(question, turn)).toEqual(valid)
  for (const bad of [
    { ...valid, results: [...results, 'hit'] },
    { ...valid, results: results.map(() => 'right') },
    { ...valid, notes: [null] },
    { ...valid, fell_into_trap: 'false' },
    { ...valid, delivery: 'maybe' },
    { ...valid, delivery_note: 7 },
  ]) {
    reply(bad)
    expect(await aiAttempt(question, turn)).toBeNull()
  }
  // A reply without delivery still scores on content, rather than falling back to the rules
  const { delivery: _d, delivery_note: _n, ...content } = valid
  reply(content)
  expect(await aiAttempt(question, turn)).toEqual(content)
})

test('coordinator only accepts offered roles/topics and known setup enums', async () => {
  const valid = {
    role: 'unchanged',
    mix: 'full',
    topics_changed: false,
    topics: [],
    difficulty: 'adaptive',
    length: 'quick',
    source: 'all',
    all_of_list: false,
    start: false,
    reply: '',
    note: '',
  }
  reply(valid)
  expect(await aiCoordinator(coordinator)).toEqual(valid)
  for (const bad of [
    { ...valid, mix: 'made-up' },
    { ...valid, role: 'invented' },
    { ...valid, topics: ['invented'] },
    { ...valid, start: 'false' },
  ]) {
    reply(bad)
    expect(await aiCoordinator(coordinator)).toBeNull()
  }
})

test('deadline covers a hanging response body and abort invalidates an already delivered reply', async () => {
  vi.useFakeTimers()
  try {
    let signal!: AbortSignal
    vi.stubGlobal('fetch', async (_: unknown, init: RequestInit) => {
      signal = init.signal!
      return {
        ok: true,
        json: () =>
          new Promise((_, reject) =>
            signal.addEventListener('abort', () =>
              reject(new DOMException('Aborted', 'AbortError')),
            ),
          ),
      }
    })
    const pending = aiSession(session)
    await vi.advanceTimersByTimeAsync(30_000)
    expect(await pending).toBeNull()
    expect(signal.aborted).toBe(true)
    let finish!: (value: unknown) => void
    vi.stubGlobal('fetch', async () => ({
      ok: true,
      json: () =>
        new Promise((resolve) => {
          finish = resolve
        }),
    }))
    const abort = new AbortController()
    const late = aiSession(session, abort.signal)
    await Promise.resolve()
    abort.abort()
    finish({ reply: 'Late', current: 'done', updates: [] })
    expect(await late).toBeNull()
  } finally {
    vi.useRealTimers()
  }
})
