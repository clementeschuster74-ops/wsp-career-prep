import { CHAPTERS, CURRICULA, ICON_FILLS, type Chapter, type Role } from './curriculum'
import type { Lesson } from './lessons'
import type { useProgress } from './progress'
import { sessionCoverage } from './relevance'
import { sessionStatus } from './sessionStatus'

// The few study sessions to concentrate on, ahead of the whole library: ones teaching the
// student's weak spots, ones they've started, then unstarted ones that teach the most of their list
// (see data/relevance). The cards don't say which kind they are.

type Pick = { lesson: Lesson; chapter: Chapter; iconFill: string }

const ALL = CHAPTERS.flatMap((chapter) =>
  CURRICULA[chapter].flatMap((section, row) =>
    section.lessons.map((lesson) => ({
      lesson,
      chapter,
      iconFill: ICON_FILLS[row % ICON_FILLS.length],
    })),
  ),
)

export function forYouSessions(
  role: Role,
  progress: ReturnType<typeof useProgress>,
  weak: Record<string, string[]>,
  limit = 4,
): Pick[] {
  const status = (l: Lesson) => sessionStatus(l, progress)
  // Candidates of each kind, in order: teaches your weak spots (the most first), started and not
  // done (as each card's status shows it), then not started and teaching the most of your list: the
  // largest share of its syllabus on the list (must-know concepts counting double), then the most.
  const weakOnes = ALL.filter((p) => weak[p.lesson.id]?.length).sort(
    (a, b) => weak[b.lesson.id].length - weak[a.lesson.id].length,
  )
  const continuing = ALL.filter((p) => status(p.lesson) === 'in-progress')
  const coverage = sessionCoverage(role)
  const points = (id: string) =>
    2 * (coverage.get(id)?.mustKnow ?? 0) + (coverage.get(id)?.essential ?? 0)
  const share = (id: string) => points(id) / (2 * coverage.get(id)!.total)
  const listed = ALL.filter(
    (p) => coverage.has(p.lesson.id) && status(p.lesson) === 'not-started',
  ).sort(
    (a, b) => share(b.lesson.id) - share(a.lesson.id) || points(b.lesson.id) - points(a.lesson.id),
  )
  // Each kind gets a share (2 weak, 1 continue, 1 from your list), then spare slots go in that
  // order.
  const picks: Pick[] = []
  const add = (p: Pick) => {
    if (picks.length < limit && !picks.some((x) => x.lesson.id === p.lesson.id)) picks.push(p)
  }
  weakOnes.slice(0, 2).forEach(add)
  continuing.slice(0, 1).forEach(add)
  listed.slice(0, 1).forEach(add)
  ;[...weakOnes, ...continuing, ...listed].forEach(add)
  return picks
}
