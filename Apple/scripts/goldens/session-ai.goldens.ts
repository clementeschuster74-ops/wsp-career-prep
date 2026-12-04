import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test, vi } from 'vitest'
import { CURRICULA } from '@/data/curriculum'
import { syllabusWithGoals } from '@/data/goals'
import { syllabusFor } from '@/data/syllabus'
import { aiSession } from '@/lib/sessionAI'
import { checkSession } from '../../../server/validation'

// Real request bodies and reply checks of the web's src/lib/sessionAI.ts for the native parity
// test (Apple/Tests/SessionAITests.swift): SessionView's opening and mid-session turns (with an
// attached question, files and a focus concept outside the syllabus) and DrillPanel's inline
// turn, on real sessions' syllabi; whether the server's checkSession accepts each body; and which
// replies the call accepts. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/session-ai.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

type Request = Parameters<typeof aiSession>[0]

test('sessionAI goldens', async () => {
  // Every AI body carries the student model (lib/withLearner), which is dated: fix the day.
  vi.useFakeTimers({ toFake: ['Date'] })
  vi.setSystemTime(Date.UTC(2026, 9, 15, 12))
  const lessons = Object.values(CURRICULA)
    .flatMap((sections) => sections.flatMap((s) => s.lessons.map((l) => l.id)))
    .filter((id) => syllabusFor(id).length > 0)
    .filter((_, i) => i % 25 === 0)

  let next: unknown = null
  const bodies: unknown[] = []
  vi.stubGlobal(
    'fetch',
    vi.fn(async (_url: RequestInfo | URL, init?: RequestInit) => {
      bodies.push(JSON.parse(String(init?.body)))
      return { ok: true, json: async () => next }
    }),
  )

  const cases = []
  const replySets: Record<string, Record<string, unknown>> = {}
  for (const lessonId of lessons) {
    const syllabus = syllabusWithGoals(lessonId)
    const [first, last] = [syllabus[0], syllabus[syllabus.length - 1]]
    const focus = { id: 'synthetic-focus', title: 'Synthetic focus', goal: 'Understand it.' }
    const lesson = { title: `Lesson ${lessonId}`, intro: 'Synthetic intro.' }
    const history = [
      { from: 'coach' as const, text: 'Where should we start?' },
      { from: 'student' as const, text: 'Synthetic answer' },
    ]
    const record = [
      { concept: first.id, standing: 'not-drilled' as const, drilledIn: 0, missedIn: [] },
      {
        concept: last.id,
        standing: 'needs-work' as const,
        drilledIn: 3,
        missedIn: [{ number: 'ACC-2', takeaway: 'Synthetic takeaway.' }, { number: 'ACC-1' }],
      },
    ]
    const requests: [string, Request][] = [
      [
        'open',
        { lesson, syllabus, status: {}, current: null, onCurrent: 0, focus: null, record: [], fromDrill: null, history: [], text: '', attached: null },
      ],
      [
        'mid',
        {
          lesson,
          syllabus,
          status: { [first.id]: 'understood', [last.id]: 'shaky' },
          current: last.id,
          onCurrent: 2,
          focus: null,
          record,
          fromDrill: null,
          history,
          text: 'Synthetic question',
          attached: { number: 'ACC-1', q: 'Synthetic q', a: 'Synthetic a', answerShown: false },
          files: [{ name: 'notes.txt', content: 'Synthetic file' }],
        },
      ],
      [
        'focus',
        { lesson, syllabus, status: {}, current: null, onCurrent: 0, focus, record, fromDrill: null, history: [], text: '', attached: null },
      ],
      [
        'inline',
        {
          lesson,
          syllabus,
          status: { [first.id]: 'shaky' },
          current: first.id,
          focus: null,
          record,
          fromDrill: { number: 'ACC-1', q: 'Synthetic q', score: 6.5, takeaway: '' },
          inline: true,
          history,
          text: 'Teach me',
        },
      ],
    ]
    const replies: [string, unknown][] = [
      ['first', { reply: 'r', current: first.id, updates: [{ concept: first.id, status: 'understood' }] }],
      ['done', { reply: 'r', current: 'done', updates: [{ concept: last.id, status: 'shaky' }] }],
      ['focus', { reply: 'r', current: focus.id, updates: [{ concept: focus.id, status: 'shaky' }] }],
      ['invented', { reply: 'r', current: first.id, updates: [{ concept: 'invented', status: 'understood' }] }],
      ['mastered', { reply: 'r', current: first.id, updates: [{ concept: first.id, status: 'mastered' }] }],
      ['explained', { reply: 'r', current: first.id, updates: [{ concept: first.id, status: 'shaky', explained: true }] }],
      ['currentDoneConcept', { reply: 'r', current: first.id, updates: [{ concept: 'done', status: 'shaky' }] }],
      ['null', null],
      ['empty', {}],
      ['error', { error: 'unavailable' }],
      ['badReply', { reply: 42 }],
      ['inventedCurrent', { reply: 'x', current: 'invented', updates: [] }],
    ]
    replySets[lessonId] = Object.fromEntries(replies)
    for (const [name, request] of requests) {
      const accepted: Record<string, boolean> = {}
      for (const [replyName, reply] of replies) {
        next = reply
        accepted[replyName] = (await aiSession(request)) !== null
      }
      const body = bodies.at(-1)
      cases.push({ lessonId, name, request, body, server: checkSession(body) !== null, accepted })
    }
  }
  out('session-ai.json', { replies: replySets, cases })
})
