import { CheckCircleIcon, CircleHalfIcon } from '@phosphor-icons/react'
import type { CSSProperties, ReactNode } from 'react'
import {
  CHAPTERS,
  CURRICULA,
  ICON_FILLS,
  type Chapter,
  type LessonStatus,
  type Section,
} from '@/data/curriculum'
import type { Lesson, LessonIcon as IconName } from '@/data/lessons'
import { useProgress } from '@/data/progress'
import { sessionStatus } from '@/data/sessionStatus'
import { useLessonIcons } from '@/lib/lessonIcons'
import { cn, normalize } from '@/lib/utils'

const STATUS_LABEL: Record<LessonStatus, string> = {
  'not-started': 'Not started',
  'in-progress': 'In progress',
  complete: 'Complete',
}

// Matches the lesson title or intro (read for the search, not shown), or every lesson in a section
// whose name matches.
function matching(curriculum: Section[], query: string) {
  const q = normalize(query.trim())
  return (
    curriculum
      // Row color is picked before filtering, so a section keeps its color while searching.
      .map((section, row) => ({
        section,
        iconFill: ICON_FILLS[row % ICON_FILLS.length],
        lessons:
          !q || normalize(section.title).includes(q)
            ? section.lessons
            : section.lessons.filter((l) => normalize(`${l.title} ${l.intro}`).includes(q)),
      }))
      .filter((s) => s.lessons.length > 0)
  )
}

// A search looks in every topic (people often search because they don't know where something
// lives): the current topic's matches first, then other topics that have any.
// The Status filter applies to results too.
export function SessionSearchResults({
  current,
  query,
  status = null,
  onOpen,
}: {
  // The topic open in the library, or null on All
  current: Chapter | null
  query: string
  status?: LessonStatus | null
  onOpen?: (lessonId: string) => void
}) {
  const progress = useProgress()
  const has = (c: Chapter) =>
    matching(CURRICULA[c], query).some((s) =>
      s.lessons.some((l) => !status || sessionStatus(l, progress) === status),
    )
  const others = CHAPTERS.filter((c) => c !== current && has(c))
  const here = current !== null && has(current)
  if (!here && others.length === 0) return <CurriculumSections curriculum={[]} query={query} />
  return (
    <>
      {here ? (
        <CurriculumSections
          curriculum={CURRICULA[current!]}
          query={query}
          status={status}
          onOpen={onOpen}
        />
      ) : (
        current && <p className="mt-7 text-[13px] text-card-body">No matches in {current}.</p>
      )}
      {current && others.length > 0 && (
        <p className="mt-10 text-[13px] font-medium text-muted">Also in other topics</p>
      )}
      {others.map((c) => (
        <section key={c} aria-label={c} className="mt-4">
          <h2 className="text-[18px] font-semibold text-ink-strong">{c}</h2>
          <CurriculumSections
            curriculum={CURRICULA[c]}
            query={query}
            status={status}
            onOpen={onOpen}
          />
        </section>
      ))}
    </>
  )
}

export function CurriculumSections({
  curriculum,
  query = '',
  status: only = null,
  onOpen,
}: {
  curriculum: Section[]
  query?: string
  // The Status filter: only sessions in this state, or all of them.
  status?: LessonStatus | null
  onOpen?: (lessonId: string) => void
}) {
  const topic = query.trim()
  const progress = useProgress()
  const status = (l: Lesson) => sessionStatus(l, progress)
  const shown = (l: Lesson) => !only || status(l) === only
  const sections = matching(curriculum, query)
    .map((s) => ({ ...s, lessons: s.lessons.filter(shown) }))
    .filter((s) => s.lessons.length > 0)

  if (sections.length === 0 && !topic) {
    return (
      <p className="mt-12 text-center text-[13.5px] text-card-body">
        No sessions here match that filter.
      </p>
    )
  }
  if (sections.length === 0) {
    return (
      <p className="mt-12 text-center text-[13.5px] text-card-body">
        No session covers &ldquo;{topic}&rdquo; yet.
      </p>
    )
  }

  // Two columns once the content column is wide enough (container query), one below that.
  return (
    <div className="@container">
      {sections.map(({ section, lessons, iconFill }) => (
        <section
          key={section.id}
          aria-labelledby={`${section.id}-title`}
          className="mt-7"
          style={{ '--color-icon-fill': iconFill } as CSSProperties}
        >
          <SectionHeader
            id={`${section.id}-title`}
            title={section.title}
            done={section.lessons.filter((l) => status(l) === 'complete').length}
            total={section.lessons.length}
          />
          <div className="grid grid-cols-1 gap-3 @3xl:grid-cols-2">
            {lessons.map((lesson) => (
              <LessonCard
                key={lesson.id}
                icon={<LessonIcon icon={lesson.icon} />}
                title={lesson.title}
                status={<StatusIcon status={status(lesson)} />}
                onClick={() => onOpen?.(lesson.id)}
              />
            ))}
          </div>
        </section>
      ))}
    </div>
  )
}

// A topic's name and how far through it you are: a segment for each session, green once it's
// complete. The count is for screen readers.
function SectionHeader({
  id,
  title,
  done,
  total,
}: {
  id: string
  title: string
  done: number
  total: number
}) {
  return (
    <div className="mb-4 flex min-h-6 flex-wrap items-center justify-between gap-2">
      <h2 id={id} className="text-[15px] font-semibold text-ink-strong">
        {title}
      </h2>
      <span className="sr-only">
        {done} of {total} complete
      </span>
      <span aria-hidden="true" className="flex w-32 gap-0.5">
        {Array.from({ length: total }, (_, i) => (
          <span
            key={i}
            className={cn('h-1.5 flex-1 rounded-full', i < done ? 'bg-progress' : 'bg-tab')}
          />
        ))}
      </span>
    </div>
  )
}

// The ink outline with a solid fill in the row's color (see .icon-duotone in index.css). Its place
// is kept while the icons' file is on its way (lib/lessonIcons).
export function LessonIcon({ icon }: { icon: IconName }) {
  const Icon = useLessonIcons()?.[icon]
  return (
    <span className="flex size-[47px] shrink-0 items-center justify-center">
      {Icon && <Icon size={36} weight="duotone" className="icon-duotone text-ink-strong" />}
    </span>
  )
}

export function LessonCard({
  icon,
  title,
  status,
  onClick,
}: {
  icon: ReactNode
  title: string
  status?: ReactNode
  onClick?: () => void
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      className="flex h-full w-full items-center gap-3 rounded-card border border-card-border bg-card p-4 text-left transition-colors hover:border-card-border-hover hover:bg-row"
    >
      {icon}
      <span className="min-w-0 flex-1 text-[15px] leading-snug font-medium text-ink-strong">
        {title}
      </span>
      {status && <span className="shrink-0">{status}</span>}
    </button>
  )
}

// Status is shown by shape, not color, so it never competes with the colored section icons.
// Not started shows nothing.
export function StatusIcon({ status, size = 18 }: { status: LessonStatus; size?: number }) {
  if (status === 'not-started') return null
  const Icon = status === 'complete' ? CheckCircleIcon : CircleHalfIcon
  const label = STATUS_LABEL[status]
  return (
    <span role="img" aria-label={label} title={label} className="flex text-status">
      <Icon size={size} weight="fill" />
    </span>
  )
}
