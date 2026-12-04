// Study session syllabi: the concepts each session teaches, in teaching order, with what the student
// should understand by the end of each. Read from ./concepts (one file per topic, alongside the
// question tags) without loading any questions, so the Study Sessions pages stay light.

export type SessionStatus = 'understood' | 'shaky'
// A session's concept, and with what the student should understand by the end of it (the goals
// load apart, with the session: data/goals).
export type SyllabusConcept = { id: string; title: string }
export type SyllabusItem = SyllabusConcept & { goal: string }

import files from 'virtual:wsp-data/concepts'

const TITLES: Record<string, string> = {}
const SYLLABI: Record<string, SyllabusConcept[]> = {}
// Titles first: a syllabus can borrow a concept from another topic's file.
for (const file of Object.values(files)) for (const c of file.concepts) TITLES[c.id] = c.title
for (const file of Object.values(files)) {
  for (const [lesson, items] of Object.entries(file.syllabus ?? {}))
    SYLLABI[lesson] = items.map((id) => ({ id, title: TITLES[id] }))
}

// A session's concepts in order (every session has a syllabus).
export const syllabusFor = (lessonId: string) => SYLLABI[lessonId] ?? []

// Only a concept's own id: a link can carry any text ("constructor"), which is no concept.
export const conceptTitle = (id: string): string | undefined =>
  Object.hasOwn(TITLES, id) ? TITLES[id] : undefined
