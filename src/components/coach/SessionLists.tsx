import { ArrowRight, BookOpen, UsersRound, type LucideIcon } from 'lucide-react'
import { ActionList, ActionRow } from './CoachStart'
import { useId, useState, type CSSProperties, type ReactNode } from 'react'
import { WeakIcon } from '@/components/questions/MetaIcons'
import { sourceQuestions } from '@/data/mock'
import { forYouSessions } from '@/data/forYou'
import type { Lesson } from '@/data/lessons'
import { useProgress } from '@/data/progress'
import { sessionItems, type SessionItem } from '@/data/sessionItems'
import { matchingLessons } from '@/data/sessions'
import { suggestionsFor } from '@/components/mock/suggestions'
import { goTo, openMockSetup, type SessionType } from '@/lib/coachMode'
import { useRole } from '@/lib/role'
import { relativeDay } from '@/lib/utils'
import { useWeakLessons } from '@/lib/weakLessons'

// Sessions' lists: the short one above the start screen's composer, and the full overview on the
// library page. They read the mock interviews' data, so they load when Sessions opens.

const KIND_ICON: Record<SessionItem['kind'], LucideIcon> = { study: BookOpen, mock: UsersRound }
const KindIcon = ({ kind }: { kind: SessionItem['kind'] }) => {
  const Icon = KIND_ICON[kind]
  return <Icon className="study-kind" strokeWidth={1.75} aria-hidden="true" />
}

function useSessionData() {
  const progress = useProgress()
  const role = useRole()
  return { progress, role, ...sessionItems(progress, role) }
}

// Above the start screen's composer: up to three sessions to pick up (study and mock), then two
// suggestions for the picked type; while searching Study, the sessions that match. Titles are for
// screen readers (the rows speak for themselves), and a list with nothing to show isn't drawn.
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
    // None: sending it asks the Coach, with no list or sentence in the way
    if (!matches.length) return null
    return (
      <ActionList title="Matching sessions" hideTitle>
        {matches.map((l) => (
          <ActionRow
            key={l.id}
            icon={BookOpen}
            title={l.title}
            onClick={() => onOpenLesson(l.id)}
          />
        ))}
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
              time={s.time}
              onClick={() => openMockSetup(s.id)}
            />
          ))
  if (!inProgress.length && !suggestions.length) return null
  return (
    <ActionList
      title={
        inProgress.length ? 'Jump back in' : type === 'study' ? 'For you' : 'A good place to start'
      }
      hideTitle
      action={
        <SeeAll to={type === 'study' || inProgress.length ? '/sessions' : '/mock-interviews'} />
      }
    >
      {inProgress.slice(0, 3).map((item) => (
        <ActionRow
          key={item.id}
          icon={KIND_ICON[item.kind]}
          title={item.title}
          meter={item.share}
          hidden={`${item.kind === 'study' ? item.progress : item.next}, ${relativeDay(item.at)}`}
          onClick={() => goTo(item.to)}
        />
      ))}
      {suggestions}
    </ActionList>
  )
}

// The list's way to everything: its last row, the arrow in the icons' column and the words in cyan.
const SeeAll = ({ to }: { to: string }) => (
  <button type="button" className="coach-action text-brand" onClick={() => goTo(to)}>
    <span className="coach-action-icon">
      <ArrowRight className="size-[18px] text-brand" strokeWidth={2} aria-hidden="true" />
    </span>
    <span className="font-medium">See all</span>
  </button>
)

const SHOWN = 3

// The library page's overview: everything in progress, For you, and what's finished. A section with
// nothing in it isn't drawn.
export function SessionsOverview({ onOpenLesson }: { onOpenLesson: (id: string) => void }) {
  const { progress, role, inProgress, finished } = useSessionData()
  const weak = useWeakLessons(progress)
  const [all, setAll] = useState(false)
  // A suggestion as its lesson's icon and title; nothing to read past the name.
  const card = (lesson: Lesson) => (
    <button
      key={lesson.id}
      type="button"
      className="study-card"
      onClick={() => onOpenLesson(lesson.id)}
    >
      <lesson.icon
        size={28}
        weight="duotone"
        aria-hidden="true"
        className="icon-duotone shrink-0 text-ink-strong"
        style={{ '--color-icon-fill': 'var(--color-tab)' } as CSSProperties}
      />
      <span className="text-[14px] font-semibold text-ink-strong">{lesson.title}</span>
    </button>
  )
  // Not what's already in progress above
  const forYou = forYouSessions(role, progress, weak, 6)
    .filter((p) => !inProgress.some((i) => i.id === p.lesson.id))
    .slice(0, 4)
  return (
    <>
      {inProgress.length > 0 && (
        <Section title="In progress">
          <ul className="study-list">
            {inProgress.slice(0, all ? undefined : SHOWN).map((item) => (
              <li key={item.id}>
                <button type="button" className="study-row" onClick={() => goTo(item.to)}>
                  {/* Study or mock as its icon, said in words to screen readers */}
                  <KindIcon kind={item.kind} />
                  <span className="min-w-0">
                    <span className="block text-[14px] font-semibold break-words text-ink-strong">
                      <span className="sr-only">
                        {item.kind === 'study' ? 'Study session: ' : 'Mock interview: '}
                      </span>
                      {item.title}
                    </span>
                    <span className="mt-0.5 block text-[12.5px] break-words text-card-body">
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
        </Section>
      )}
      {forYou.length > 0 && (
        <Section title="For you">
          <div className="study-cards">{forYou.map((p) => card(p.lesson))}</div>
        </Section>
      )}
      {finished.length > 0 && (
        <Section title="Finished">
          <ul className="study-list">
            {finished.map((item) => (
              // The whole row opens it. Its verb ("See feedback", "Open"), kind, score and date
              // are the button's label; the row shows the kind as an icon and the rest as figures.
              <li key={item.id}>
                <button
                  type="button"
                  className="study-done"
                  aria-label={`${item.action}: ${item.title}, ${item.kind === 'study' ? 'study session' : 'mock interview'}, ${item.meta}`}
                  onClick={() => goTo(item.to)}
                >
                  <KindIcon kind={item.kind} />
                  <span className="min-w-0 text-[14px] break-words text-ink-strong">
                    {item.title}
                  </span>
                  <span className="study-done-meta">
                    {item.shaky > 0 && (
                      <span className="flex items-center gap-1 text-shaky">
                        <WeakIcon className="size-3.5" aria-hidden="true" />
                        {item.shaky}
                      </span>
                    )}
                    {item.meta}
                  </span>
                  <ArrowRight
                    className="size-4 shrink-0 text-icon-muted"
                    strokeWidth={2}
                    aria-hidden="true"
                  />
                </button>
              </li>
            ))}
          </ul>
        </Section>
      )}
    </>
  )
}

function Section({ title, children }: { title: string; children: ReactNode }) {
  const id = useId()
  return (
    <section className="coach-start-section enter-fade" aria-labelledby={id}>
      <h2 id={id} className="mb-2.5 text-[15px] font-semibold text-ink-strong">
        {title}
      </h2>
      {children}
    </section>
  )
}
