// Study session syllabi: the concepts each session teaches, in teaching order, with what the student
// should understand by the end of each. Read from ./concepts (one file per topic, alongside the
// question tags) without loading any questions, so the Study Sessions pages stay light.

export type SessionStatus = 'understood' | 'shaky'
export type SyllabusItem = { id: string; title: string; goal: string }

type ConceptFile = {
  concepts: { id: string; title: string; lessons: string[] }[]
  syllabus?: Record<string, { concept: string; goal: string }[]>
}
const files = import.meta.glob<ConceptFile>('./concepts/*.json', {
  eager: true,
  import: 'default',
})

const TITLES: Record<string, string> = {}
const SYLLABI: Record<string, SyllabusItem[]> = {}
// Titles first: a syllabus can borrow a concept from another topic's file.
for (const file of Object.values(files)) for (const c of file.concepts) TITLES[c.id] = c.title
for (const file of Object.values(files)) {
  for (const [lesson, items] of Object.entries(file.syllabus ?? {}))
    SYLLABI[lesson] = items.map((i) => ({ id: i.concept, title: TITLES[i.concept], goal: i.goal }))
}

// A session's concepts in order (every session has a syllabus).
export const syllabusFor = (lessonId: string) => SYLLABI[lessonId] ?? []

// A concept by id (for a session opened on it from Focus Areas), with a generic goal when it
// isn't in that session's syllabus.
export const conceptItem = (id: string): SyllabusItem | null =>
  TITLES[id]
    ? (Object.values(SYLLABI)
        .flat()
        .find((i) => i.id === id) ?? { id, title: TITLES[id], goal: `Understand ${TITLES[id]}.` })
    : null
