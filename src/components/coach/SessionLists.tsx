import { ArrowRight, BookOpen, Compass, Target, UsersRound, type LucideIcon } from 'lucide-react'
import { ActionList, ActionRow } from './ActionList'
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
import { useLessonIcons } from '@/lib/lessonIcons'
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

// Above the start screen's composer: three rows, like Chat's starters, each a different kind of
// step where there are enough (the newest session to pick up, then a session that teaches a weak
// spot, then one new from your list; for Mock, its suggestions), each with its own icon; while
// searching Study, the three sessions that match best. Where each stands is said to screen readers
// only, and a list with nothing to show isn't drawn.
const SHOWN = 3
type Row = {
  key: string
  icon: LucideIcon
  title: string
  time?: string
  hidden?: string
  onClick: () => void
}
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
    const matches = matchingLessons(query).slice(0, SHOWN)
    // None: sending it asks the Coach, with no list or sentence in the way
    if (!matches.length) return null
    return (
      <>
        <SeeAll to="/sessions" />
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
      </>
    )
  }
  const started: Row[] = inProgress.map((item) => ({
    key: item.id,
    icon: KIND_ICON[item.kind],
    title: item.title,
    hidden: `${item.kind === 'study' ? item.progress : item.next}, ${relativeDay(item.at)}`,
    onClick: () => goTo(item.to),
  }))
  const suggested: Row[] =
    type === 'study'
      ? forYouSessions(role, progress, weak, 6)
          .filter((p) => !inProgress.some((i) => i.id === p.lesson.id))
          .map(({ lesson }) => ({
            key: lesson.id,
            icon: weak[lesson.id]?.length ? Target : Compass,
            title: lesson.title,
            onClick: () => onOpenLesson(lesson.id),
          }))
      : suggestionsFor(role, (s) => sourceQuestions(s, role, lists).length, progress.drills).map(
          (s) => ({
            key: s.id,
            icon: UsersRound,
            title: s.title,
            time: s.time,
            onClick: () => openMockSetup(s.id),
          }),
        )
  const all = [...started, ...suggested]
  // The first of each kind, in order, then the rest of the list fills any row left
  const rows = all.filter((r, i) => all.findIndex((x) => x.icon === r.icon) === i).slice(0, SHOWN)
  for (const r of all) if (rows.length < SHOWN && !rows.includes(r)) rows.push(r)
  if (!rows.length) return null
  return (
    <>
      <SeeAll to={type === 'study' || inProgress.length ? '/sessions' : '/mock-interviews'} />
      <ActionList
        title={
          inProgress.length
            ? 'Jump back in'
            : type === 'study'
              ? 'For you'
              : 'A good place to start'
        }
        hideTitle
      >
        {rows.map(({ key, ...row }) => (
          <ActionRow key={key} {...row} />
        ))}
      </ActionList>
    </>
  )
}

// The way to everything, small in the page's top right corner (index.css) and named for where it
// goes: the words in cyan, then an arrow that sways toward it while the pointer is on it.
const SeeAll = ({ to }: { to: string }) => (
  <button type="button" className="coach-see-all" onClick={() => goTo(to)}>
    {to === '/sessions' ? 'All sessions' : 'All mock interviews'}
    <ArrowRight className="size-4" strokeWidth={2} aria-hidden="true" />
  </button>
)

// The library page's overview: everything in progress, For you, and what's finished. A section with
// nothing in it isn't drawn.
export function SessionsOverview({ onOpenLesson }: { onOpenLesson: (id: string) => void }) {
  const { progress, role, inProgress, finished } = useSessionData()
  const weak = useWeakLessons(progress)
  const [all, setAll] = useState(false)
  const icons = useLessonIcons()
  // A suggestion as its lesson's icon and title; nothing to read past the name.
  const card = (lesson: Lesson) => {
    const Icon = icons?.[lesson.icon]
    return (
      <button
        key={lesson.id}
        type="button"
        className="study-card"
        onClick={() => onOpenLesson(lesson.id)}
      >
        {/* Its place is kept while the icons' file is on its way (lib/lessonIcons) */}
        {Icon ? (
          <Icon
            size={28}
            weight="duotone"
            aria-hidden="true"
            className="icon-duotone shrink-0 text-ink-strong"
            style={{ '--color-icon-fill': 'var(--color-tab)' } as CSSProperties}
          />
        ) : (
          <span className="size-7 shrink-0" />
        )}
        <span className="text-[14px] font-semibold text-ink-strong">{lesson.title}</span>
      </button>
    )
  }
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
                    <span className="mt-0.5 block text-[13px] break-words text-card-body">
                      {item.next}
                    </span>
                  </span>
                  <span className="study-row-meter">
                    <span className="sr-only">{item.progress}</span>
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
