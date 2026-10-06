import type { CSSProperties } from 'react'
import type { Role } from '@/data/curriculum'
import { forYouSessions } from '@/data/forYou'
import { useProgress } from '@/data/progress'
import { sessionStatus } from '@/data/sessionStatus'
import { LessonCard, LessonIcon, StatusIcon } from './CurriculumSections'

// The few study sessions to concentrate on, ahead of the whole library: ones teaching the
// student's weak spots, ones they've started, then ones that teach the most of their list.
// The cards are the library's, with nothing added about why each is here.

export function ForYouSessions({
  role,
  weak,
  onOpen,
  onBrowse,
}: {
  role: Role
  weak: Record<string, string[]>
  onOpen: (lessonId: string) => void
  onBrowse: () => void
}) {
  const progress = useProgress()
  const picks = forYouSessions(role, progress, weak, 6)
  return (
    <section aria-label="For you" className="mt-5">
      <p className="text-[12.5px] text-card-body">
        Where to concentrate for {role}, from your drills, mock interviews and sessions.
      </p>
      {picks.length === 0 && (
        <p className="mt-6 text-[13.5px] text-card-body">
          Nothing to suggest right now.{' '}
          <button
            type="button"
            onClick={onBrowse}
            className="font-medium text-ink-strong underline"
          >
            Browse all sessions
          </button>
        </p>
      )}
      <div className="mt-3 grid grid-cols-1 gap-[11px] md:grid-cols-2">
        {picks.map((p) => (
          <div key={p.lesson.id} style={{ '--color-icon-fill': p.iconFill } as CSSProperties}>
            <LessonCard
              icon={<LessonIcon icon={p.lesson.icon} />}
              title={p.lesson.title}
              intro={p.lesson.intro}
              status={<StatusIcon status={sessionStatus(p.lesson, progress)} />}
              onClick={() => onOpen(p.lesson.id)}
            />
          </div>
        ))}
      </div>
    </section>
  )
}
