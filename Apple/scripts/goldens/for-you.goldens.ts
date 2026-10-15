import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
import { CHAPTERS, CURRICULA, ROLES } from '@/data/curriculum'
import { forYouSessions } from '@/data/forYou'
import type { useProgress } from '@/data/progress'
import { syllabusFor } from '@/data/syllabus'

// Real outputs of src/data/forYou.ts for the native parity test: every role, under progress and
// weak-spot states built from the bundled curriculum's own sessions and syllabi (nothing, weak spots
// only with ties, sessions started, sessions done, everything at once), at limits 4, 2 and 10. The
// progress and weak map are in the JSON (`states`, by name) so the Swift test reads the same input. Never edit the JSON
// by hand:
//   npx vitest run --config Apple/scripts/goldens/for-you.vitest.config.ts
type Progress = ReturnType<typeof useProgress>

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

const lessons = CHAPTERS.flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons))
const withSyllabus = lessons.filter((l) => syllabusFor(l.id).length > 1)
const ids = (l: { id: string }) => syllabusFor(l.id).map((x) => x.id)

// Started: one concept shaky. Done: every concept understood.
const started = (p: Progress, picks: { id: string }[]) => {
  for (const l of picks) p.sessions[l.id] = { [ids(l)[0]]: { status: 'shaky', at: T } }
  return p
}
const done = (p: Progress, picks: { id: string }[]) => {
  for (const l of picks)
    p.sessions[l.id] = Object.fromEntries(ids(l).map((id, i) => [id, { status: 'understood', at: T + i }]))
  return p
}
const step = (n: number) => withSyllabus.filter((_, i) => i % n === 1)

// Weak spots: lesson id -> concept titles (only the counts matter), with ties and an unknown id.
const weakSome: Record<string, string[]> = {
  [withSyllabus[3].id]: ['a'],
  [withSyllabus[7].id]: ['a', 'b', 'c'],
  [withSyllabus[11].id]: ['a', 'b'],
  [withSyllabus[15].id]: ['a', 'b', 'c'],
  'not-a-session': ['a', 'b', 'c', 'd'],
}
const weakOne: Record<string, string[]> = { [withSyllabus[5].id]: ['a'] }

const scenarios = (): Record<string, { progress: Progress; weak: Record<string, string[]> }> => ({
  nothing: { progress: empty(), weak: {} },
  weakOnly: { progress: empty(), weak: weakSome },
  weakOne: { progress: empty(), weak: weakOne },
  started: { progress: started(empty(), step(9)), weak: {} },
  doneMany: { progress: done(empty(), step(2)), weak: {} },
  // Every session done: nothing continuing or unstarted is left.
  allDone: { progress: done(empty(), withSyllabus), weak: {} },
  mixed: { progress: done(started(empty(), step(7)), step(5)), weak: weakSome },
  // A weak session that's also started, so it must appear once.
  overlap: { progress: started(empty(), [withSyllabus[7], withSyllabus[3], withSyllabus[20]]), weak: weakSome },
})

test('forYouSessions goldens', () => {
  const states = scenarios()
  const cases = ROLES.flatMap((role) =>
    Object.entries(states).flatMap(([name, { progress, weak }]) =>
      [4, 2, 10].map((limit) => ({
        role,
        name,
        limit,
        picks: forYouSessions(role, progress, weak, limit).map((p) => ({
          lesson: p.lesson.id,
          chapter: p.chapter,
        })),
      })),
    ),
  )
  out('for-you.json', { states, cases })
})
