import { CheckCircleIcon } from '@phosphor-icons/react'
import { ArrowRight, BookOpen, UsersRound, type LucideIcon } from 'lucide-react'
import { ActionList, ActionRow } from './CoachStart'
import { useId, useState, type ReactNode } from 'react'
import { DIFFICULTIES, sourceQuestions } from '@/data/mock'
import { forYouSessions } from '@/data/forYou'
import type { Lesson } from '@/data/lessons'
import { useProgress } from '@/data/progress'
import { sessionItems, type SessionItem } from '@/data/sessionItems'
import { matchingLessons } from '@/data/sessions'
import { syllabusFor } from '@/data/syllabus'
import { suggestionsFor } from '@/components/mock/suggestions'
import { goTo, openMockSetup, type SessionType } from '@/lib/coachMode'
import { useRole } from '@/lib/role'
import { relativeDay } from '@/lib/utils'
import { useWeakLessons } from '@/lib/weakLessons'

// Sessions' lists: the short one above the start screen's composer, and the full overview on the
// library page. They read the mock interviews' data, so they load when Sessions opens.

const KIND_ICON: Record<SessionItem['kind'], LucideIcon> = { study: BookOpen, mock: UsersRound }

function useSessionData() {
  const progress = useProgress()
  const role = useRole()
  return { progress, role, ...sessionItems(progress, role) }
}

// Above the start screen's composer: up to three sessions to pick up (study and mock), then two
// suggestions for the picked type; while searching Study, the sessions that match.
export function JumpBackIn({
  type,
  query,
  onOpenLesson,
}: {
  type: SessionType
  query: string
  onOpenLesson: (id: string) => void
}) {
  const { progress, role, inProgress } = useSessionData()
  const weak = useWeakLessons(progress)
  const lists = { drills: progress.drills, starred: progress.starred }
  if (type === 'study' && query) {
    const matches = matchingLessons(query).slice(0, 4)
    return (
      <ActionList title="Matching sessions">
        {matches.length ? (
          matches.map((l) => (
            <ActionRow
              key={l.id}
              icon={BookOpen}
              title={l.title}
              meta={`${syllabusFor(l.id).length} concepts`}
              onClick={() => onOpenLesson(l.id)}
            />
          ))
        ) : (
          <li className="coach-action-empty">
            No study session matches. Send it and the Coach will answer.
          </li>
        )}
      </ActionList>
    )
  }
  const suggestions =
    type === 'study'
      ? forYouSessions(role, progress, weak, 4)
          .filter((p) => !inProgress.some((i) => i.id === p.lesson.id))
          .slice(0, 2)
          .map(({ lesson }) => (
            <ActionRow
              key={lesson.id}
              icon={BookOpen}
              title={lesson.title}
              meta={`For you · ${syllabusFor(lesson.id).length} concepts`}
              suggestion
              onClick={() => onOpenLesson(lesson.id)}
            />
          ))
      : suggestionsFor(role, (s) => sourceQuestions(s, role, lists).length, progress.drills)
          .slice(0, 2)
          .map((s) => (
            <ActionRow
              key={s.id}
              icon={UsersRound}
              title={s.title}
              meta={`${s.time} · ${DIFFICULTIES[s.setup.difficulty].label}`}
              suggestion
              onClick={() => openMockSetup(s.id)}
            />
          ))
  return (
    <ActionList
      title={
        inProgress.length ? 'Jump back in' : type === 'study' ? 'For you' : 'A good place to start'
      }
      action={
        <Link to={type === 'study' || inProgress.length ? '/sessions' : '/mock-interviews'}>
          See all
        </Link>
      }
    >
      {inProgress.slice(0, 3).map((item) => (
        <ActionRow
          key={item.id}
          icon={KIND_ICON[item.kind]}
          title={item.title}
          meta={`${item.kind === 'study' ? item.progress : item.next} · ${relativeDay(item.at)}`}
          onClick={() => goTo(item.to)}
        />
      ))}
      {suggestions}
    </ActionList>
  )
}

const Link = ({ to, children }: { to: string; children: ReactNode }) => (
  <button type="button" className="coach-start-link" onClick={() => goTo(to)}>
    {children}
  </button>
)

const SHOWN = 3

// The library page's overview: everything in progress, For you, and what's finished.
export function SessionsOverview({ onOpenLesson }: { onOpenLesson: (id: string) => void }) {
  const { progress, role, inProgress, finished } = useSessionData()
  const weak = useWeakLessons(progress)
  const [all, setAll] = useState(false)
  const card = (lesson: Lesson) => (
    <button
      key={lesson.id}
      type="button"
      className="study-card"
      onClick={() => onOpenLesson(lesson.id)}
    >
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
  const forYou = forYouSessions(role, progress, weak, 4)
  return (
    <>
      <Section
        title="Pick up where you left off"
        aside={inProgress.length > 0 && `${inProgress.length} in progress`}
      >
        {inProgress.length ? (
          <>
            <ul className="study-list">
              {inProgress.slice(0, all ? undefined : SHOWN).map((item) => (
                <li key={item.id}>
                  <button type="button" className="study-row" onClick={() => goTo(item.to)}>
                    <span className="study-badge">{item.kind === 'study' ? 'Study' : 'Mock'}</span>
                    <span className="min-w-0">
                      <span className="block truncate text-[14px] font-semibold text-ink-strong">
                        {item.title}
                      </span>
                      <span className="mt-0.5 block truncate text-[12.5px] text-card-body">
                        {item.next}
                      </span>
                    </span>
                    <span className="study-row-meter">
                      <span className="text-[12px] text-card-body">{item.progress}</span>
                      <span className="study-meter" aria-hidden="true">
                        <span style={{ width: `${100 * item.share}%` }} />
                      </span>
                    </span>
                    <span className="study-row-when">{relativeDay(item.at)}</span>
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
                aria-expanded={all}
                onClick={() => setAll(!all)}
              >
                {all ? 'Show fewer' : `Show all ${inProgress.length}`}
              </button>
            )}
          </>
        ) : (
          <p className="text-[13.5px] text-card-body">Sessions you start show up here.</p>
        )}
      </Section>
      <Section title="For you, from your drills and mocks">
        {forYou.length ? (
          <div className="study-cards">{forYou.map((p) => card(p.lesson))}</div>
        ) : (
          <p className="text-[13.5px] text-card-body">Nothing to suggest right now.</p>
        )}
      </Section>
      <Section title="Finished">
        {finished.length ? (
          <ul className="study-list">
            {finished.map((item) => (
              <li key={item.id} className="study-done">
                <span className="flex text-status" role="img" aria-label="Finished">
                  <CheckCircleIcon size={18} weight="fill" />
                </span>
                <span className="min-w-0 flex-1 text-[14px] text-ink-strong">{item.title}</span>
                <span className="text-[12.5px] text-card-body">{item.meta}</span>
                <button type="button" className="study-done-action" onClick={() => goTo(item.to)}>
                  {item.action}
                  <span className="sr-only">: {item.title}</span>
                </button>
              </li>
            ))}
          </ul>
        ) : (
          <p className="text-[13.5px] text-card-body">Sessions you finish show up here.</p>
        )}
      </Section>
    </>
  )
}

function Section({
  title,
  aside,
  children,
}: {
  title: string
  aside?: ReactNode
  children: ReactNode
}) {
  const id = useId()
  return (
    <section className="coach-start-section enter-fade" aria-labelledby={id}>
      <div className="mb-2.5 flex items-baseline justify-between gap-3">
        <h2 id={id} className="text-[13px] font-semibold text-card-body">
          {title}
        </h2>
        {aside && <span className="text-[12.5px] text-card-body">{aside}</span>}
      </div>
      {children}
    </section>
  )
}
