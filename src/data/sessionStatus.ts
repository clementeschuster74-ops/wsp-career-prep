import type { LessonStatus } from './curriculum'
import type { Lesson } from './lessons'
import { conversationsFor, type useProgress } from './progress'
import { syllabusFor } from './syllabus'

// A study session's status from what the student has done in it: done once every concept in its
// syllabus is understood, in progress once they've started (a concept checked, or a
// conversation), otherwise the lesson's own status.
type Progress = ReturnType<typeof useProgress>

// A session's concepts: the curriculum's, or a built session's own (data/built).
const conceptsOf = (id: string, progress: Progress) =>
  progress.sets[id]?.session?.concepts ?? syllabusFor(id)

export function sessionStatus(lesson: Lesson, progress: Progress): LessonStatus {
  const items = conceptsOf(lesson.id, progress)
  const marks = progress.sessions[lesson.id] ?? {}
  const understood = items.filter((i) => marks[i.id]?.status === 'understood').length
  if (items.length && understood === items.length) return 'complete'
  if (Object.keys(marks).length || conversationsFor(progress, lesson.id).length)
    return 'in-progress'
  return lesson.status
}

// Where the student is in a session: how many of its concepts are understood or shaky, the concept
// it's on (the latest conversation's, else the first not yet understood), and when they last
// studied it.
export function sessionProgress(lessonId: string, progress: Progress) {
  const syllabus = conceptsOf(lessonId, progress)
  const marks = progress.sessions[lessonId] ?? {}
  const conversations = conversationsFor(progress, lessonId)
  const count = (status: string) => syllabus.filter((i) => marks[i.id]?.status === status).length
  return {
    syllabus,
    marks,
    conversations,
    understood: count('understood'),
    shaky: count('shaky'),
    current:
      syllabus.find((i) => i.id === conversations[0]?.current) ??
      syllabus.find((i) => marks[i.id]?.status !== 'understood'),
    last: Math.max(
      0,
      ...Object.values(marks).map((m) => m.at),
      ...conversations.map((c) => c.updatedAt),
    ),
  }
}

// The library's Status filter (in the Filters menu on All sessions).
export const SESSION_STATUSES: { id: LessonStatus; label: string }[] = [
  { id: 'in-progress', label: 'In progress' },
  { id: 'not-started', label: 'Not started' },
  { id: 'complete', label: 'Done' },
]
