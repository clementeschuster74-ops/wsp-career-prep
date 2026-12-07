import { builtLesson, builtSessions } from './built'
import { CHAPTERS, CURRICULA } from './curriculum'
import { average, outOf, shapeOf, type MockSetup } from './mock'
import { mocksByDate, mockTitle, type Progress } from './progress'
import { sessionProgress, sessionStatus } from './sessionStatus'
import { relativeDay } from '@/lib/utils'

// The AI Coach's Sessions, study and mock together: what's in progress (newest first) and what's
// finished, each with where it stands and where it opens.
export type SessionItem = {
  kind: 'study' | 'mock'
  id: string
  title: string
  // The next step: "Next: <concept>" or "Question 4 of 11".
  next: string
  // "2 of 10 understood" / "3 of 11 answered", and the share done.
  progress: string
  share: number
  at: number
  to: string
}
type FinishedItem = {
  kind: 'study' | 'mock'
  id: string
  title: string
  // "8.3/10 · Oct 6" for a mock, "Oct 5" for a study session.
  meta: string
  // What opening it does, in words: "See feedback", "Open", "Review 2 shaky concepts".
  action: string
  // Shaky concepts left to review (a study session's).
  shaky: number
  at: number
  to: string
}

const LESSONS = CHAPTERS.flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons))
export const LESSON_COUNT = LESSONS.length

export function sessionItems(progress: Progress, role: string) {
  const inProgress: SessionItem[] = []
  const finished: FinishedItem[] = []
  for (const lesson of [...LESSONS, ...builtSessions(progress).map(builtLesson)]) {
    const status = sessionStatus(lesson, progress)
    if (status === 'not-started') continue
    const p = sessionProgress(lesson.id, progress)
    const base = { kind: 'study' as const, id: lesson.id, title: lesson.title, at: p.last }
    const to = `/sessions/${lesson.id}`
    if (status === 'in-progress')
      inProgress.push({
        ...base,
        next: p.current ? `Next: ${p.current.title}` : 'All concepts checked',
        progress: `${p.understood} of ${p.syllabus.length} understood`,
        share: p.understood / (p.syllabus.length || 1),
        to,
      })
    else
      finished.push({
        ...base,
        meta: relativeDay(p.last),
        action: p.shaky ? `Review ${p.shaky} shaky concept${p.shaky === 1 ? '' : 's'}` : 'Open',
        shaky: p.shaky,
        to,
      })
  }
  for (const m of mocksByDate(progress).filter((m) => m.role === role)) {
    const answers = m.rounds.flatMap((r) => r.answers)
    const { rounds, perRound } = shapeOf(m.setup as MockSetup)
    const total = rounds * perRound
    const base = { kind: 'mock' as const, id: m.id, title: mockTitle(m), at: m.updatedAt }
    const to = `/mock-interviews/${m.id}`
    if (!m.done)
      inProgress.push({
        ...base,
        next: `Question ${Math.min(answers.length + 1, total)} of ${total}`,
        progress: `${answers.length} of ${total} answered`,
        share: answers.length / total,
        to,
      })
    else {
      const avg = average(answers.map((a) => a.score))
      finished.push({
        ...base,
        meta: `${avg === null ? '' : `${outOf(avg)} · `}${relativeDay(m.updatedAt)}`,
        action: 'See feedback',
        shaky: 0,
        to,
      })
    }
  }
  const newest = (a: { at: number }, b: { at: number }) => b.at - a.at
  return { inProgress: inProgress.sort(newest), finished: finished.sort(newest) }
}
