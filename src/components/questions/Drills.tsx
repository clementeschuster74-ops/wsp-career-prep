import { ChevronRight, Dumbbell, Target } from 'lucide-react'
import { useId, useMemo, useState } from 'react'
import { ScoreDot } from '@/components/questions/MetaIcons'
import { ActionMenu, type MenuAction } from '@/components/shared/ActionMenu'
import { primaryButton, secondaryButton } from '@/components/shared/buttons'
import { CHAPTER_SHORT, chaptersFor, type Chapter, type Lesson, type Role } from '@/data/curriculum'
import {
  SET_TIERS,
  drillQuestions,
  drillUrl,
  extraQuestions,
  extraUrl,
  orderedTopics,
  rareTopics,
  redoQuestions,
  redoStartUrl,
  setName,
  setQuestions,
  setStartUrl,
  tierStart,
  upNext,
} from '@/data/drillOrder'
import { conceptsUnderstood } from '@/data/focus'
import { scoreBandOf, useProgress, type DrillRecord } from '@/data/progress'
import type { QuestionInfo } from '@/data/questionMeta'
import { navigate, useLocation } from '@/lib/router'
import { questionsUrl, readQuestionView, topicSlug } from '@/lib/routes'
import { useRole } from '@/lib/role'
import { cn } from '@/lib/utils'

// The Drills tab, where Questions opens: a row per category in the role's order, with how far its
// two sets (Core, the always-asked questions; Depth, the often-asked) have come and one action each,
// then a Redo Shaky once some are. Opened (one at a time, in the address, so Back from a drill
// returns to it open), a category lists its topics: each a study session first, with its own drill
// and extra practice behind a menu. Topics only rarely asked for the role fold away at the end.
// Every drill is a sealed set (see lib/routes DrillSet) that returns here.
export function Drills({ onOpenLesson }: { onOpenLesson: (lessonId: string) => void }) {
  const role = useRole()
  const { drills } = useProgress()
  const view = readQuestionView(useLocation().params)
  const opened = view.topic && view.topic !== 'all' ? view.topic : null
  const here = questionsUrl({ ...view, drills: true })
  const categories = useMemo(
    () =>
      chaptersFor(role)
        .map((topic) => ({
          topic,
          sets: SET_TIERS.map((tier) => ({
            tier,
            ...tally(setQuestions(role, topic, tier), drills),
          })),
          redo: redoQuestions(role, topic, drills).length,
        }))
        .filter((c) => c.sets.some((s) => s.total > 0)),
    [role, drills],
  )
  const toggle = (topic: Chapter) =>
    navigate(questionsUrl({ ...view, drills: true, topic: opened === topic ? null : topic }), {
      replace: true,
    })

  // One primary button on the page: the next step of the first category, in the role's order,
  // with something left to do; every other set's button is secondary.
  const lead = categories.find(({ topic }) => upNext(role, topic, drills, here))?.topic
  return (
    <ul aria-label="Categories" className="question-list @container mt-5">
      {categories.map(({ topic, sets, redo }) => {
        const open = opened === topic
        const next = topic === lead ? upNext(role, topic, drills, here) : null
        const panelId = `drills-${topicSlug(topic)}`
        return (
          <li
            key={topic}
            data-open={open || undefined}
            className="rounded-xl border border-transparent transition-colors data-[open]:border-card-border data-[open]:bg-surface"
          >
            <div className="grid gap-x-6 gap-y-3 px-3 py-4 @[46rem]:grid-cols-[12rem_1fr_1fr_8.5rem] @[46rem]:items-center">
              <div className="flex items-center justify-between gap-3 @[46rem]:block">
                <h2
                  title={CHAPTER_SHORT[topic] === topic ? undefined : topic}
                  className="text-[15px] leading-snug font-semibold text-ink-strong"
                >
                  {CHAPTER_SHORT[topic]}
                </h2>
                <button
                  type="button"
                  aria-expanded={open}
                  aria-controls={panelId}
                  onClick={() => toggle(topic)}
                  className="touch-target -ml-2 flex min-h-8 shrink-0 items-center gap-1 rounded-full px-2 text-[12.5px] whitespace-nowrap text-card-body transition-colors hover:bg-row hover:text-ink-strong @[46rem]:mt-1"
                >
                  <ChevronRight
                    aria-hidden="true"
                    className={cn('size-3.5 transition-transform', open && 'rotate-90')}
                    strokeWidth={2}
                  />
                  Study by topic
                </button>
              </div>
              {sets.map((s) => {
                const url = setStartUrl(role, topic, s.tier, drills, here)
                const name = setName(topic, s.tier)
                const verb = s.drilled === 0 ? 'Start' : s.drilled < s.total ? 'Continue' : 'Review'
                return (
                  <div key={s.tier} className="flex items-center gap-3">
                    <div className="min-w-0 flex-1">
                      <p className="text-[12.5px] text-ink">
                        <span className="font-medium text-ink-strong">
                          {s.tier === 'always' ? 'Core' : 'Depth'}
                        </span>{' '}
                        {s.total ? (
                          <>
                            <span className="tabular-nums">
                              {s.drilled} of {s.total}
                            </span>
                            {s.shaky > 0 && (
                              <>
                                {' · '}
                                <span className="inline-flex items-center gap-1">
                                  <ScoreDot band="shaky" />
                                  {s.shaky} Shaky
                                </span>
                              </>
                            )}
                          </>
                        ) : (
                          <span className="text-muted">None for {role}</span>
                        )}
                      </p>
                      <Bar value={s.total ? s.drilled / s.total : 0} />
                    </div>
                    {url && (
                      <button
                        type="button"
                        aria-label={`${verb} ${name}`}
                        onClick={() => navigate(url)}
                        className={cn(
                          next?.name === name ? primaryButton : secondaryButton,
                          'w-[5.75rem] shrink-0',
                        )}
                      >
                        {verb}
                      </button>
                    )}
                  </div>
                )
              })}
              {/* Once some are Shaky; the grid cell stays so the rows line up */}
              <div className="@[46rem]:justify-self-end">
                {redo > 0 && (
                  <button
                    type="button"
                    aria-label={`Redo Shaky ${CHAPTER_SHORT[topic]}`}
                    onClick={() => navigate(redoStartUrl(role, topic, drills, here)!)}
                    className={cn(
                      next?.kind === 'redo' ? primaryButton : secondaryButton,
                      'max-[700px]:w-full',
                    )}
                  >
                    Redo Shaky
                  </button>
                )}
              </div>
            </div>
            {open && (
              <Topics id={panelId} role={role} topic={topic} here={here} onStudy={onOpenLesson} />
            )}
          </li>
        )
      })}
    </ul>
  )
}

// How far a set has come: its size, how many are drilled, and how many of those sit at Shaky.
function tally(questions: QuestionInfo[], drills: Record<string, DrillRecord>) {
  const bands = questions.map((x) => scoreBandOf(drills[x.id]))
  return {
    total: questions.length,
    drilled: bands.filter((b) => b !== 'none').length,
    shaky: bands.filter((b) => b === 'shaky').length,
  }
}

// A thin meter: the words beside it say how it's going, the fill just how full.
function Bar({ value }: { value: number }) {
  return (
    <span aria-hidden="true" className="mt-1.5 block h-1 overflow-hidden rounded-full bg-ink/10">
      <span
        className="meter-fill block h-full rounded-full bg-meter"
        style={{ width: `${Math.round(value * 100)}%` }}
      />
    </span>
  )
}

// An opened category's topics, most asked first; the rarely asked ones fold away after them.
function Topics({
  id,
  role,
  topic,
  here,
  onStudy,
}: {
  id: string
  role: Role
  topic: Chapter
  here: string
  onStudy: (lessonId: string) => void
}) {
  const [showRare, setShowRare] = useState(false)
  const rareId = useId()
  const rare = rareTopics(role, topic)
  const rows = (lessons: Lesson[], isRare: boolean) =>
    lessons.map((lesson) => (
      <TopicRow
        key={lesson.id}
        role={role}
        topic={topic}
        lesson={lesson}
        rare={isRare}
        here={here}
        onStudy={onStudy}
      />
    ))
  return (
    <section id={id} aria-label={`Study by topic: ${topic}`} className="px-3 pb-3">
      <ul className="border-t border-card-border">
        {rows(
          orderedTopics(role, topic).map((t) => t.lesson),
          false,
        )}
      </ul>
      {rare.length > 0 && (
        <>
          <button
            type="button"
            aria-expanded={showRare}
            aria-controls={rareId}
            onClick={() => setShowRare((v) => !v)}
            className="touch-target -ml-2 flex min-h-9 items-center gap-1.5 rounded-full px-2 text-[13px] font-medium text-ink-strong transition-colors hover:bg-row"
          >
            <ChevronRight
              aria-hidden="true"
              className={cn('size-4 transition-transform', showRare && 'rotate-90')}
              strokeWidth={2}
            />
            Less common for {role} <span className="font-normal text-muted">({rare.length})</span>
          </button>
          {showRare && (
            <ul id={rareId} className="border-t border-card-border">
              {rows(
                rare.map((t) => t.lesson),
                true,
              )}
            </ul>
          )}
        </>
      )}
    </section>
  )
}

// One topic: its study session is the action; its own drill, and extra practice (questions rarely
// asked for the role), are behind the menu. A rarely asked topic drills those instead.
function TopicRow({
  role,
  topic,
  lesson,
  rare,
  here,
  onStudy,
}: {
  role: Role
  topic: Chapter
  lesson: Lesson
  rare: boolean
  here: string
  onStudy: (lessonId: string) => void
}) {
  const { drills, sessions } = useProgress()
  const c = conceptsUnderstood(lesson.id, drills, sessions)
  const own = rare ? extraQuestions(role, topic, lesson.id) : drillQuestions(role, topic, lesson.id)
  const extra = rare ? [] : extraQuestions(role, topic, lesson.id)
  const actions: MenuAction[] = [
    {
      icon: Target,
      label: 'Drill These Questions',
      onSelect: () =>
        navigate(
          (rare ? extraUrl : drillUrl)(topic, lesson.id, tierStart(own, drills).number, here),
        ),
    },
    ...(extra.length
      ? [
          {
            icon: Dumbbell,
            label: 'Extra Practice',
            onSelect: () =>
              navigate(extraUrl(topic, lesson.id, tierStart(extra, drills).number, here)),
          },
        ]
      : []),
  ]
  return (
    <li className="grid grid-cols-[1fr_auto_auto] items-center gap-x-2 gap-y-1 border-b border-card-border py-2 pl-1 last:border-b-0 @[46rem]:grid-cols-[1fr_12rem_auto_auto] @[46rem]:gap-x-4">
      <h3 className="min-w-0 py-1 text-[14px] leading-snug font-medium text-ink-strong">
        {lesson.title}
      </h3>
      {c.total > 0 && (
        <div className="order-last col-span-3 @[46rem]:order-none @[46rem]:col-span-1">
          <p className="flex justify-between gap-2 text-[12px] text-card-body">
            Concepts Understood
            <span className="tabular-nums">
              {c.understood} of {c.total}
            </span>
          </p>
          <Bar value={c.understood / c.total} />
        </div>
      )}
      <button
        type="button"
        aria-label={`${c.understood === c.total && c.total > 0 ? 'Review' : 'Study'} ${lesson.title}`}
        onClick={() => onStudy(lesson.id)}
        className={cn(secondaryButton, '@[46rem]:col-start-3')}
      >
        {c.understood === c.total && c.total > 0 ? 'Review' : 'Study'}
      </button>
      <ActionMenu
        label={`More for ${lesson.title}`}
        actions={actions}
        className="text-icon-muted hover:text-ink-strong"
      />
    </li>
  )
}
