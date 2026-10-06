import type { LessonStatus } from './curriculum'
import type { Lesson } from './lessons'
import { conversationsFor, type useProgress } from './progress'
import { syllabusFor } from './syllabus'

// A study session's status from what the student has done in it: done once every concept in its
// syllabus is understood, in progress once they've started (a concept checked, or a
// conversation), otherwise the lesson's own status.
type Progress = ReturnType<typeof useProgress>

export function sessionStatus(lesson: Lesson, progress: Progress): LessonStatus {
  const items = syllabusFor(lesson.id)
  const marks = progress.sessions[lesson.id] ?? {}
  const understood = items.filter((i) => marks[i.id]?.status === 'understood').length
  if (items.length && understood === items.length) return 'complete'
  if (Object.keys(marks).length || conversationsFor(progress, lesson.id).length)
    return 'in-progress'
  return lesson.status
}

// The library's Status filter (in the Filters menu on All sessions).
export const SESSION_STATUSES: { id: LessonStatus; label: string }[] = [
  { id: 'in-progress', label: 'In progress' },
  { id: 'not-started', label: 'Not started' },
  { id: 'complete', label: 'Done' },
]
