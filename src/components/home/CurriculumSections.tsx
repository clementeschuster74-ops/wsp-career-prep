import { CheckCircleIcon, CircleHalfIcon, type Icon as PhosphorIcon } from '@phosphor-icons/react'
import type { CSSProperties, ReactNode } from 'react'
import {
  CHAPTERS,
  CURRICULA,
  ICON_FILLS,
  type Chapter,
  type LessonStatus,
  type Section,
} from '@/data/curriculum'
import type { Lesson } from '@/data/lessons'
import { useProgress } from '@/data/progress'
import { sessionStatus } from '@/data/sessionStatus'
import { normalize } from '@/lib/utils'

const STATUS_LABEL: Record<LessonStatus, string> = {
  'not-started': 'Not started',
  'in-progress': 'In progress',
  complete: 'Complete',
}

// Matches the lesson title or intro, or every lesson in a section whose name matches.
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
  current: Chapter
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
  const here = has(current)
  if (!here && others.length === 0) return <CurriculumSections curriculum={[]} query={query} />
  return (
    <>
      {here ? (
        <CurriculumSections
          curriculum={CURRICULA[current]}
          query={query}
          status={status}
          onOpen={onOpen}
        />
      ) : (
        <p className="mt-7 text-[13px] text-card-body">No matches in {current}.</p>
      )}
      {others.length > 0 && (
        <p className="mt-10 text-[12px] font-medium text-muted">Also in other topics</p>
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
            aside={`${section.lessons.filter((l) => status(l) === 'complete').length} of ${section.lessons.length} complete`}
          />
          <div className="grid grid-cols-1 gap-[11px] @3xl:grid-cols-2">
            {lessons.map((lesson) => (
              <LessonCard
                key={lesson.id}
                icon={<LessonIcon icon={lesson.icon} />}
                title={lesson.title}
                intro={lesson.intro}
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

function SectionHeader({ id, title, aside }: { id: string; title: string; aside?: string }) {
  return (
    <div className="mb-4 flex min-h-6 flex-wrap items-center justify-between gap-2">
      <h2 id={id} className="text-[15px] font-semibold text-ink-strong">
        {title}
      </h2>
      {aside && <span className="text-[11.5px] text-card-body">{aside}</span>}
    </div>
  )
}

// Dark outline with a solid fill in the row's color (see .icon-duotone in index.css).
export function LessonIcon({ icon: Icon }: { icon: PhosphorIcon }) {
  return (
    <span className="flex size-[47px] shrink-0 items-center justify-center">
      <Icon size={36} weight="duotone" className="icon-duotone text-ink-strong" />
    </span>
  )
}

export function LessonCard({
  icon,
  title,
  intro,
  status,
  onClick,
}: {
  icon: ReactNode
  title: string
  intro: string
  status?: ReactNode
  onClick?: () => void
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      className="flex h-full w-full gap-3 rounded-xl border border-card-border bg-card p-4 text-left transition-colors hover:border-card-border-hover hover:bg-row"
    >
      {icon}
      <span className="flex min-w-0 flex-1 flex-col">
        <span className="text-[15px] leading-snug font-medium text-ink-strong">{title}</span>
        <span className="mt-1 line-clamp-2 text-[13px] leading-normal text-card-body">{intro}</span>
      </span>
      {status && <span className="mt-px shrink-0">{status}</span>}
    </button>
  )
}

// Status is shown by shape, not color, so it never competes with the colored section icons.
// Not started shows nothing. Also used by the sidebar's recent sessions.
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
