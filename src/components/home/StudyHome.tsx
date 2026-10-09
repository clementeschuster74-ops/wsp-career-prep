import { CheckCircleIcon } from '@phosphor-icons/react'
import { ArrowRight } from 'lucide-react'
import { useState } from 'react'
import { StartSection } from '@/components/coach/CoachStart'
import { CHAPTERS, CURRICULA } from '@/data/curriculum'
import { forYouSessions } from '@/data/forYou'
import type { Lesson } from '@/data/lessons'
import { useProgress } from '@/data/progress'
import { sessionProgress, sessionStatus } from '@/data/sessionStatus'
import { syllabusFor } from '@/data/syllabus'
import { matchingLessons } from '@/data/sessions'
import { goTo } from '@/lib/coachMode'
import { useRole } from '@/lib/role'
import { relativeDay } from '@/lib/utils'
import { useWeakLessons } from '@/lib/weakLessons'

const ALL = CHAPTERS.flatMap((c) =>
  CURRICULA[c].flatMap((s) => s.lessons.map((lesson) => ({ lesson, section: s.title }))),
)

const SHOWN = 3

// Study's page, below its composer: sessions to pick up, For you, and finished ones; while
// searching, the sessions that match.
export function StudyHome({ query, onOpen }: { query: string; onOpen: (id: string) => void }) {
  const progress = useProgress()
  const role = useRole()
  const weak = useWeakLessons(progress)
  const [allInProgress, setAllInProgress] = useState(false)
  const card = (lesson: Lesson) => (
    <button key={lesson.id} type="button" className="study-card" onClick={() => onOpen(lesson.id)}>
      <span className="flex items-baseline justify-between gap-2">
        <span className="text-[14px] font-semibold text-ink-strong">{lesson.title}</span>
        <span className="shrink-0 text-[12px] text-card-body">
          {syllabusFor(lesson.id).length} concepts
        </span>
      </span>
      <span className="mt-1 line-clamp-2 text-[13px] leading-[1.45] text-card-body">
        {lesson.intro}
      </span>
    </button>
  )

  if (query) {
    const matches = matchingLessons(query)
    return (
      <StartSection title="Matching sessions">
        {matches.length ? (
          <div className="study-cards">{matches.slice(0, 8).map(card)}</div>
        ) : (
          <p className="text-[13.5px] text-card-body">No study session matches “{query}”.</p>
        )}
      </StartSection>
    )
  }

  const started = ALL.map(({ lesson }) => ({
    lesson,
    status: sessionStatus(lesson, progress),
    ...sessionProgress(lesson.id, progress),
  })).sort((a, b) => b.last - a.last)
  const inProgress = started.filter((s) => s.status === 'in-progress')
  const finished = started.filter((s) => s.status === 'complete')
  const forYou = forYouSessions(role, progress, weak, 4)

  return (
    <>
      <StartSection
        title="Pick up where you left off"
        action={
          inProgress.length > 0 && (
            <span className="text-[12.5px] text-card-body">{inProgress.length} in progress</span>
          )
        }
      >
        {inProgress.length ? (
          <>
            <ul className="study-list">
              {inProgress.slice(0, allInProgress ? undefined : SHOWN).map((s) => (
                <li key={s.lesson.id}>
                  <button type="button" className="study-row" onClick={() => onOpen(s.lesson.id)}>
                    <span className="min-w-0">
                      <span className="block text-[14px] font-semibold text-ink-strong">
                        {s.lesson.title}
                      </span>
                      {s.current && (
                        <span className="mt-0.5 block truncate text-[12.5px] text-card-body">
                          Next: {s.current.title}
                        </span>
                      )}
                    </span>
                    <span className="study-row-meter">
                      <span className="text-[12px] text-card-body">
                        {s.understood} of {s.syllabus.length} understood
                      </span>
                      <span className="study-meter" aria-hidden="true">
                        <span
                          style={{ width: `${(100 * s.understood) / (s.syllabus.length || 1)}%` }}
                        />
                      </span>
                    </span>
                    <span className="study-row-when">{relativeDay(s.last)}</span>
                    <ArrowRight
                      className="size-4 shrink-0 text-icon-muted max-[600px]:hidden"
                      strokeWidth={2}
                      aria-hidden="true"
                    />
                  </button>
                </li>
              ))}
            </ul>
            {inProgress.length > SHOWN && (
              <button
                type="button"
                className="coach-start-link mt-1.5"
                aria-expanded={allInProgress}
                onClick={() => setAllInProgress(!allInProgress)}
              >
                {allInProgress ? 'Show fewer' : `Show all ${inProgress.length} in progress`}
              </button>
            )}
          </>
        ) : (
          <p className="text-[13.5px] text-card-body">Sessions you start show up here.</p>
        )}
      </StartSection>

      <StartSection
        title="For you, from your drills and mocks"
        action={
          <button
            type="button"
            className="coach-start-link"
            onClick={() => goTo('/sessions?show=all')}
          >
            All {ALL.length} sessions
          </button>
        }
      >
        {forYou.length ? (
          <div className="study-cards">{forYou.map((p) => card(p.lesson))}</div>
        ) : (
          <p className="text-[13.5px] text-card-body">Nothing to suggest right now.</p>
        )}
      </StartSection>

      <StartSection title="Finished">
        {finished.length ? (
          <ul className="study-list">
            {finished.map((s) => (
              <li key={s.lesson.id} className="study-done">
                <span className="flex text-status" role="img" aria-label="Complete">
                  <CheckCircleIcon size={18} weight="fill" />
                </span>
                <span className="min-w-0 flex-1 text-[14px] text-ink-strong">{s.lesson.title}</span>
                <span className="text-[12.5px] text-card-body">{relativeDay(s.last)}</span>
                <button
                  type="button"
                  className="study-done-action"
                  onClick={() => onOpen(s.lesson.id)}
                >
                  {s.shaky ? `Review ${s.shaky} shaky concept${s.shaky === 1 ? '' : 's'}` : 'Open'}
                  <span className="sr-only">: {s.lesson.title}</span>
                </button>
              </li>
            ))}
          </ul>
        ) : (
          <p className="text-[13.5px] text-card-body">Sessions you finish show up here.</p>
        )}
      </StartSection>
    </>
  )
}
