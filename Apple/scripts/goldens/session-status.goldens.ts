import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
import { CHAPTERS, CURRICULA, type Lesson } from '@/data/curriculum'
import type { Conversation, useProgress } from '@/data/progress'
import { SESSION_STATUSES, sessionProgress, sessionStatus } from '@/data/sessionStatus'
import { syllabusFor } from '@/data/syllabus'

// Real outputs of src/data/sessionStatus.ts for the native parity test: every session of the bundled
// curriculum under a set of progress states built from its own syllabus (empty, one shaky concept,
// all understood, all but the last, a conversation only, two conversations with a current concept,
// a mark on a concept outside the syllabus, a finished conversation). The progress itself is in the
// JSON so the Swift test reads the same input. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/session-status.vitest.config.ts
type Progress = ReturnType<typeof useProgress>
type Marks = Progress['sessions'][string]

const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

const T = Date.UTC(2026, 0, 3, 12)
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
const progressWith = (lessonId: string, marks: Marks | null, conversations: Conversation[]) => {
  const p = empty()
  if (marks) p.sessions[lessonId] = marks
  for (const c of conversations) p.conversations[c.id] = c
  // Another session's marks and conversation, which must not count here.
  p.sessions['other-session'] = { stray: { status: 'understood', at: T + 99_000 } }
  p.conversations.elsewhere = convo('elsewhere', 'other-session', T + 98_000, null)
  return p
}

const scenarios = (lesson: Lesson): Record<string, Progress> => {
  const ids = syllabusFor(lesson.id).map((x) => x.id)
  const all = (status: 'understood' | 'shaky', list: string[]) =>
    Object.fromEntries(list.map((id, i) => [id, { status, at: T + i * 1000 }])) as Marks
  return {
    empty: progressWith(lesson.id, null, []),
    emptyMarks: progressWith(lesson.id, {}, []),
    oneShaky: progressWith(lesson.id, ids[0] ? { [ids[0]]: { status: 'shaky', at: T + 5000 } } : {}, []),
    allUnderstood: progressWith(lesson.id, all('understood', ids), []),
    allButLast: progressWith(
      lesson.id,
      { ...all('understood', ids.slice(0, -1)), ...(ids.length ? { [ids[ids.length - 1]]: { status: 'shaky', at: T } } : {}) },
      [],
    ),
    conversationOnly: progressWith(lesson.id, null, [convo('c1', lesson.id, T + 7000, null)]),
    twoConversations: progressWith(lesson.id, all('shaky', ids.slice(0, 1)), [
      convo('c1', lesson.id, T + 2000, ids[0] ?? null),
      convo('c2', lesson.id, T + 3000, ids[2] ?? ids[ids.length - 1] ?? null),
    ]),
    understoodCurrent: progressWith(lesson.id, all('understood', ids.slice(0, 2)), [
      convo('c1', lesson.id, T + 500, ids[0] ?? null),
    ]),
    outsideSyllabus: progressWith(lesson.id, { 'not-a-concept': { status: 'understood', at: T + 9000 } }, []),
    finished: progressWith(lesson.id, all('understood', ids), [convo('c1', lesson.id, T + 100, 'done')]),
  }
}

test('sessionStatus goldens', () => {
  const lessons = CHAPTERS.flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons))
  const cases = lessons.flatMap((lesson) =>
    Object.entries(scenarios(lesson)).map(([name, progress]) => {
      const p = sessionProgress(lesson.id, progress)
      return {
        lesson: lesson.id,
        name,
        progress,
        status: sessionStatus(lesson, progress),
        syllabus: p.syllabus.map((x) => x.id),
        marks: Object.keys(p.marks).sort(),
        conversations: p.conversations.map((c) => c.id),
        understood: p.understood,
        shaky: p.shaky,
        current: p.current?.id ?? null,
        last: p.last,
      }
    }),
  )
  out('session-status.json', {
    lessonStatuses: [...new Set(lessons.map((l) => l.status))],
    SESSION_STATUSES,
    cases,
  })
})
