import { chatsFrom } from './coachChats'
import { searchChats, searchHistory } from './historySearch'
import type { Conversation } from './progress'

const convo = (id: string, lessonId: string, updatedAt: number, texts: string[]): Conversation => ({
  id,
  lessonId,
  startedAt: updatedAt,
  updatedAt,
  origin: { kind: 'session' },
  messages: texts.map((text, i) => ({ from: i % 2 ? 'student' : 'coach', text })),
  current: null,
  covered: [],
})
const saved = {
  a: convo('a', 'acc-fs-3', 2, [
    'What does depreciation do to cash?',
    'Goodwill is tested for impairment, not amortized.',
  ]),
  b: convo('b', 'acc-fs-1', 1, ['Walk me through the three statements.', 'Net income flows down.']),
}

test('matches conversations by what was said, grouped under their session, with a snippet', () => {
  const [hit] = searchHistory('impairment', saved)
  expect(hit.lesson.id).toBe('acc-fs-3')
  expect(hit.conversations).toHaveLength(1)
  expect(hit.conversations[0].at).toBe(1)
  expect(hit.conversations[0].snippet[1]).toBe('impairment')
})

test('matches session titles, and every word of a query anywhere in a message', () => {
  expect(searchHistory('three financial', saved).some((h) => h.titleMatch)).toBe(true)
  // Words out of order still match
  const [hit] = searchHistory('amortized goodwill', saved)
  expect(hit.conversations[0].conversation.id).toBe('a')
})

test('finds nothing with nothing typed (the dialog lists recent history instead)', () => {
  expect(searchHistory('  ', saved)).toEqual([])
})

test('lists Coach chats by title, newest first, pinned or not, leaving out archived and never-used ones', () => {
  const thread = (id: string, title: string, updatedAt: string, more = {}) => ({
    id,
    title,
    createdAt: '2026-10-01T10:00:00.000Z',
    updatedAt,
    ...more,
  })
  const chats = chatsFrom([
    thread('a', 'DCF basics', '2026-10-02T10:00:00.000Z'),
    thread('b', 'LBO returns', '2026-10-03T10:00:00.000Z', { pinned: true }),
    thread('c', 'Archived one', '2026-10-04T10:00:00.000Z', { archived: true }),
    thread('d', 'New Coach conversation', '2026-10-01T10:00:00.000Z'),
    { id: 'e' },
    null,
  ])
  expect(chats.map((c) => [c.id, c.pinned])).toEqual([
    ['b', true],
    ['a', false],
  ])
  expect(searchChats('dcf', chats).map((c) => c.title)).toEqual(['DCF basics'])
  expect(searchChats('', chats)).toEqual([])
})
