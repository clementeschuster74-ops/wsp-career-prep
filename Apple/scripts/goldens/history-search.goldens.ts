import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
import { chatsFrom } from '@/data/coachChats'
import { CHAPTERS, CURRICULA } from '@/data/curriculum'
import {
  chapterOf,
  mockHistory,
  searchChats,
  searchHistory,
  searchMocks,
  studyHistory,
} from '@/data/historySearch'
import type { Conversation, MockInterview, useProgress } from '@/data/progress'
import { syllabusFor } from '@/data/syllabus'

// Real outputs of src/data/historySearch.ts for the native parity test
// (Apple/Tests/HistorySearchTests.swift): chapterOf for every bundled session, the sidebar's study
// and mock history, and search over conversations, mock transcripts, session titles and Coach chat
// titles, for a progress state built from real sessions. The progress and chat records are in the
// JSON so the Swift test reads the same input. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/history-search.vitest.config.ts
type Progress = ReturnType<typeof useProgress>

const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

const T = Date.UTC(2026, 9, 1, 12)
const LESSONS = CHAPTERS.flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons))
// The first session of each topic, plus the two of historySearch.test.ts.
const picked = [
  ...CHAPTERS.map((c) => CURRICULA[c][0].lessons[0]),
  ...LESSONS.filter((l) => l.id === 'acc-fs-1' || l.id === 'acc-fs-3'),
]

const long =
  'Before we start, remember that interviewers care most about the logic behind each step, and ' +
  'then the enterprise value bridge comes in, which adds debt and subtracts cash to move from ' +
  'equity value, and afterwards we can talk about what happens with preferred stock and NCI.'

const texts = [
  ['What does depreciation do to cash?', 'Goodwill is tested for impairment, not amortized.'],
  ['Walk me through the three statements.', 'Net income flows down to cash flow.'],
  [long, 'Got it.'],
  ['Équity value vs ENTERPRISE value?', 'Enterprise value is equity value plus net debt.'],
  ['Short', 'impairment again, later'],
]

const convo = (i: number, lessonId: string): Conversation => ({
  id: `c${i}`,
  lessonId,
  startedAt: T + i * 1000 - 500,
  updatedAt: T + i * 1000,
  origin: i % 3 === 0 ? { kind: 'session' } : i % 3 === 1 ? { kind: 'focus', concept: 'x' } : { kind: 'drill', number: 'ACC-1' },
  messages: texts[i % texts.length].map((text, k) => ({ from: k % 2 ? 'student' : 'coach', text })),
  current: null,
  covered: [],
})

const mock = (
  id: string,
  updatedAt: number,
  setup: MockInterview['setup'],
  done: boolean,
  rounds: string[][],
): MockInterview => ({
  id,
  role: 'Investment Banking',
  setup,
  startedAt: updatedAt - 60_000,
  updatedAt,
  done,
  target: 'medium',
  rounds: rounds.map((turns) => ({
    turns: turns.map((text, k) => ({ from: k % 2 ? 'student' : 'coach', text })),
    answers: [],
  })),
})

const progress: Progress = {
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
}
picked.forEach((l, i) => {
  // Every other picked session has conversations (the later ones two), the rest marks only.
  if (i % 2 === 0) {
    progress.conversations[`c${i}`] = convo(i, l.id)
    if (i >= 4) progress.conversations[`c${i + 100}`] = convo(i + 100, l.id)
  } else {
    const first = syllabusFor(l.id)[0]
    if (first) progress.sessions[l.id] = { [first.id]: { status: 'shaky', at: T + i * 1500 } }
  }
})
// A finished session: every concept understood.
const doneLesson = picked[picked.length - 1]
progress.sessions[doneLesson.id] = Object.fromEntries(
  syllabusFor(doneLesson.id).map((x, k) => [x.id, { status: 'understood', at: T + 50_000 + k }]),
)
progress.mocks = {
  m1: mock('m1', T + 9000, { mix: 'technical', topics: ['Accounting', 'Valuation'], source: 'bank', difficulty: 'mixed', length: 'quick' }, true, [
    ['Walk me through a DCF.', 'You project free cash flow and discount it at the WACC.'],
  ]),
  m2: mock('m2', T + 19000, { mix: 'full', topics: [], source: 'bank', difficulty: 'hard', length: 'superday' }, false, [
    ['Tell me about yourself.', 'I studied finance.'],
    ['How does goodwill impairment hit the statements?', long],
  ]),
  m3: mock('m3', T + 4000, { mix: 'behavioral', topics: [], source: 'bank', difficulty: 'easy', length: 'interview' }, false, []),
}

const records = [
  { id: 'a', title: 'DCF basics', createdAt: '2026-10-01T10:00:00.000Z', updatedAt: '2026-10-02T10:00:00.000Z' },
  { id: 'b', title: 'LBO returns and the DCF', createdAt: '2026-10-01T10:00:00.000Z', updatedAt: '2026-10-03T10:00:00.000Z', pinned: true },
  { id: 'c', title: 'Archived DCF', createdAt: '2026-10-01T10:00:00.000Z', updatedAt: '2026-10-04T10:00:00.000Z', archived: true },
  { id: 'd', title: 'Returns of an LBO', createdAt: '2026-10-01T10:00:00.000Z', updatedAt: '2026-10-05T10:00:00.000Z' },
]

const titleWords = picked.map((l) => l.title.toLowerCase().split(/\s+/))
const queries = [
  '',
  '   ',
  'impairment',
  'IMPAIRMENT',
  'amortized goodwill',
  'goodwill  amortized',
  'three financial',
  'enterprise value',
  'value equity',
  'équity',
  'bridge',
  'preferred stock nci',
  'cash',
  'dcf',
  'lbo returns',
  'returns lbo',
  'zzz-not-there',
  '\tcash\n',
  ...titleWords.map((w) => w[0]),
  ...titleWords.filter((w) => w.length > 1).map((w) => `${w[w.length - 1]} ${w[0]}`),
  ...picked.map((l) => l.title),
]

const snippetOf = (s: [string, string, string]) => s

test('historySearch goldens', () => {
  const chats = chatsFrom(records)
  out('history-search.json', {
    chapterOf: [...LESSONS.map((l) => ({ id: l.id, chapter: chapterOf(l.id) ?? null })), { id: 'not-a-session', chapter: null }],
    progress,
    records,
    studyHistory: studyHistory(progress),
    mockHistory: mockHistory(progress),
    queries: queries.map((q) => ({
      query: q,
      sessions: searchHistory(q, progress.conversations).map((h) => ({
        lesson: h.lesson.id,
        chapter: h.chapter,
        titleMatch: h.titleMatch,
        conversations: h.conversations.map((c) => ({ id: c.conversation.id, at: c.at, snippet: snippetOf(c.snippet) })),
      })),
      mocks: searchMocks(q, progress.mocks).map((h) => ({ id: h.mock.id, round: h.round, at: h.at, snippet: h.snippet })),
      chats: searchChats(q, chats).map((c) => c.id),
    })),
  })
})
