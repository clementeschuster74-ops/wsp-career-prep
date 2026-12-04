import goals from 'virtual:wsp-data/goals'
import { conceptTitle, syllabusFor, type SyllabusItem } from './syllabus'

// A session's syllabus with its goals: what the student should understand by the end of each
// concept. The goal text is three quarters of the syllabus' bytes and is read only inside a
// session (its checklist, and the tutor's brief), so it loads with the session, not with the app.
const SYLLABI: Record<string, SyllabusItem[]> = {}
export const syllabusWithGoals = (lessonId: string): SyllabusItem[] =>
  (SYLLABI[lessonId] ??= syllabusFor(lessonId).map((item, i) => ({
    ...item,
    goal: goals[lessonId][i],
  })))

// A concept by id (for a session opened on it from Focus Areas), with a generic goal when it
// isn't in any session's syllabus.
export function conceptItem(id: string): SyllabusItem | null {
  const title = conceptTitle(id)
  if (!title) return null
  for (const lesson of Object.keys(goals)) {
    const item = syllabusWithGoals(lesson).find((i) => i.id === id)
    if (item) return item
  }
  return { id, title, goal: `Understand ${title}.` }
}
