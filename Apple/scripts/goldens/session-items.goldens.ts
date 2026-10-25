import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { afterEach, test, vi } from 'vitest'
import { CHAPTERS, CURRICULA, ROLES } from '@/data/curriculum'
import type { Conversation, MockInterview, useProgress } from '@/data/progress'
import { LESSON_COUNT, sessionItems } from '@/data/sessionItems'
import { syllabusFor } from '@/data/syllabus'

// Real outputs of src/data/sessionItems.ts for the native parity test (Apple/Tests/SessionItemsTests.swift):
// the AI Coach's in-progress and finished lists for progress states built from the bundled
// curriculum's own sessions and syllabi, and mock interviews of every length, done and not, for
// the role asked and another. The progress is in the JSON so the Swift test reads the same input;
// the lists are written once per time zone, since "Today" / "Oct 6" are local days. Never edit the
// JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/session-items.vitest.config.ts
type Progress = ReturnType<typeof useProgress>
type Marks = Progress['sessions'][string]

const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

// Time zones the tests may run in (wave1.goldens.ts's list). The Swift test compares its own zone.
const ZONES = [
  'UTC',
  'GMT',
  'America/New_York',
  'America/Chicago',
  'America/Denver',
  'America/Los_Angeles',
  'America/Santiago',
  'America/Sao_Paulo',
  'Europe/London',
  'Europe/Madrid',
  'Europe/Berlin',
  'Asia/Kolkata',
  'Asia/Kathmandu',
  'Asia/Shanghai',
  'Asia/Tokyo',
  'Australia/Sydney',
  'Pacific/Auckland',
]
afterEach(() => {
  delete process.env.TZ
  vi.useRealTimers()
})

const NOW = Date.UTC(2026, 9, 15, 15, 30)
const DAY = 86_400_000
const empty = (): Progress => ({
  starred: {},
  tags: {},
  drills: {},
  focus: {},
  sessions: {},
  conversations: {},
  mocks: {},
  notes: {},
  mine: {},
  sets: {},
  log: [],
})
const convo = (id: string, lessonId: string, updatedAt: number, current: string | null): Conversation => ({
  id,
  lessonId,
  startedAt: updatedAt - 1000,
  updatedAt,
  origin: { kind: 'session' },
  messages: [{ from: 'coach', text: 'x' }],
  current,
  covered: [],
})
const answer = (i: number, score: number) => ({
  number: `ACC-${i + 1}`,
  asked: `Question ${i + 1}`,
  score,
  takeaway: 'x',
})
const mock = (
  id: string,
  role: string,
  setup: MockInterview['setup'] & { count?: number; whole?: boolean },
  updatedAt: number,
  done: boolean,
  rounds: number[][],
): MockInterview => ({
  id,
  role,
  setup,
  startedAt: updatedAt - 3_600_000,
  updatedAt,
  done,
  target: 'medium',
  rounds: rounds.map((scores, r) => ({
    turns: [{ from: 'coach', text: 'x' }],
    answers: scores.map((s, i) => answer(r * 100 + i, s)),
  })),
})
const setup = (length: string, extra: { topics?: string[]; count?: number; whole?: boolean; mix?: string } = {}) => ({
  mix: extra.mix ?? 'full',
  topics: extra.topics ?? [],
  source: 'all',
  difficulty: 'adaptive',
  length,
  ...(extra.count === undefined ? {} : { count: extra.count }),
  ...(extra.whole === undefined ? {} : { whole: extra.whole }),
})

const LESSONS = CHAPTERS.flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons))
const [IB, OTHER] = [ROLES[0], ROLES[1]]

const scenarios = (): Record<string, Progress> => {
  const pick = (i: number) => LESSONS[i % LESSONS.length]
  const ids = (i: number) => syllabusFor(pick(i).id).map((x) => x.id)
  const marks = (list: string[], status: 'understood' | 'shaky', at: number) =>
    Object.fromEntries(list.map((id, k) => [id, { status, at: at + k }])) as Marks

  const study = empty()
  // In progress: two understood and one shaky, on a conversation's concept.
  study.sessions[pick(0).id] = { ...marks(ids(0).slice(0, 2), 'understood', NOW - 3 * DAY), ...marks(ids(0).slice(2, 3), 'shaky', NOW - 3 * DAY + 10) }
  study.conversations.a = convo('a', pick(0).id, NOW - 2 * DAY, ids(0)[3] ?? null)
  // In progress: a conversation only, on no concept (the first not understood is next).
  study.conversations.b = convo('b', pick(7).id, NOW - 1000, null)
  // In progress: every concept but the last understood, conversation finished.
  study.sessions[pick(13).id] = { ...marks(ids(13).slice(0, -1), 'understood', NOW - 40 * DAY), [ids(13).at(-1)!]: { status: 'shaky', at: NOW - 40 * DAY } }
  study.conversations.c = convo('c', pick(13).id, NOW - 39 * DAY, 'done')
  // Finished: every concept understood, today, yesterday, a week back and the same time as another.
  study.sessions[pick(21).id] = marks(ids(21), 'understood', NOW - 5000)
  study.sessions[pick(30).id] = marks(ids(30), 'understood', NOW - DAY)
  study.sessions[pick(44).id] = marks(ids(44), 'understood', NOW - 8 * DAY)
  study.sessions[pick(52).id] = marks(ids(52), 'understood', NOW - DAY)
  // A mark outside the syllabus still starts a session.
  study.sessions[pick(60).id] = { 'not-a-concept': { status: 'understood', at: NOW - 6 * DAY } }

  const mocks = empty()
  const add = (m: MockInterview) => (mocks.mocks[m.id] = m)
  add(mock('m-quick-open', IB, setup('quick'), NOW - 2 * DAY, false, [[7, 8, 6]]))
  add(mock('m-fresh', IB, setup('interview'), NOW - 600, false, [[]]))
  add(mock('m-superday', IB, setup('superday', { mix: 'technical' }), NOW - 4 * DAY, false, [Array(12).fill(7), [9, 4.5]]))
  add(mock('m-count', IB, setup('interview', { topics: ['Accounting', 'LBO'], count: 23, whole: true }), NOW - 20 * DAY, false, [[8]]))
  add(mock('m-full', IB, setup('quick', { count: 3 }), NOW - 30 * DAY, false, [[8, 8, 8]]))
  add(mock('m-done', IB, setup('quick'), NOW - DAY, true, [[7, 8, 6.5, 9]]))
  add(mock('m-done-unscored', IB, setup('interview', { mix: 'behavioral' }), NOW - 9 * DAY, true, [[]]))
  add(mock('m-done-round', IB, setup('interview'), NOW - 3 * DAY, true, [[6.25, 6.3]]))
  add(mock('m-done-tie', IB, setup('superday'), NOW - DAY, true, [[10], [10, 9]]))
  add(mock('m-other-role', OTHER, setup('quick'), NOW - 1000, false, [[5]]))
  add(mock('m-other-done', OTHER, setup('quick'), NOW - 2000, true, [[5]]))

  const both = empty()
  Object.assign(both.sessions, study.sessions)
  Object.assign(both.conversations, study.conversations)
  Object.assign(both.mocks, mocks.mocks)
  // A study session and a mock last touched at the same moment: study comes first, as pushed.
  both.sessions[pick(70).id] = marks(ids(70), 'understood', NOW - 2 * DAY)
  both.mocks['m-same'] = mock('m-same', IB, setup('quick'), NOW - 2 * DAY, true, [[5]])

  return { empty: empty(), study, mocks, both }
}

test('sessionItems goldens', () => {
  const states = scenarios()
  const roles = [IB, OTHER]
  const lists = Object.fromEntries(
    ZONES.map((tz) => {
      process.env.TZ = tz
      vi.useFakeTimers({ now: NOW })
      const block = Object.entries(states).flatMap(([name, progress]) =>
        roles.map((role) => ({ name, role, ...sessionItems(progress, role) })),
      )
      vi.useRealTimers()
      return [tz, block]
    }),
  )
  out('session-items.json', { now: NOW, LESSON_COUNT, states, lists })
})
