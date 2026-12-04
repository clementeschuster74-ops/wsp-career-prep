import { afterEach, expect, test, vi } from 'vitest'
import { checkDrill } from '../../server/validation'
import { scoreFromAI } from '@/data/drill'
import { aiChat } from './drillAI'

afterEach(() => vi.unstubAllGlobals())

test('a question about a drill the AI scored is a request the server accepts', async () => {
  const fetch = vi.fn(async (_url: string, _init: RequestInit) =>
    Response.json({ reply: 'Sure.', off_topic: false, wants_retry: false }),
  )
  vi.stubGlobal('fetch', fetch)
  const question = { id: 'ACC-1', q: 'Q', a: 'A', keyPoints: ['One', 'Two'] }
  const score = scoreFromAI(question, {
    results: ['hit', 'missed'],
    notes: ['You explained it.', 'You skipped it.'],
    fell_into_trap: false,
  })!
  expect(score.points[0]).toHaveProperty('note')
  await aiChat(question as Parameters<typeof aiChat>[0], score.points, [], 'Why?')
  const sent = JSON.parse(String(fetch.mock.calls[0][1].body))
  expect(checkDrill(sent)).not.toBeNull()
  expect(sent.points).toEqual([
    { point: 'One', result: 'hit' },
    { point: 'Two', result: 'missed' },
  ])
})
