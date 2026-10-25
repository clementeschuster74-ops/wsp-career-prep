import { expect, test } from 'vitest'
import { CHAPTERS, CURRICULA } from './curriculum'
import { checkRequest, type PlanRequest } from './planSchema'

// Every study session can go in a plan request, including ids with digits such as fm-3s-2.
test('a plan request accepts every study session id', () => {
  const ids = CHAPTERS.flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons.map((l) => l.id)))
  expect(ids).toContain('fm-3s-2')
  const request = (id: string): PlanRequest => ({
    role: 'Investment Banking',
    today: '2026-10-15',
    interviewDate: '2026-11-20',
    bank: '',
    weeklyGoal: 10,
    topics: [],
    questions: [],
    sessions: [{ id, title: 'Session', topic: CHAPTERS[0], weak: [] }],
    mocks: [],
  })
  expect(ids.filter((id) => !checkRequest(request(id)))).toEqual([])
  expect(checkRequest(request('Fm-3s-2'))).toBeNull()
})
