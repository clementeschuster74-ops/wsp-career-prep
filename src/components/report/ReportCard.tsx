import { ArrowRight, Check, Info } from 'lucide-react'
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { CURRICULA, type Role } from '@/data/curriculum'
import { conceptsUnderstood } from '@/data/focus'
import {
  ALL,
  learnerSummary,
  nextSteps,
  topicAction,
  useRecommendedStep,
  type Step,
} from '@/data/nextStep'
import { useProgress } from '@/data/progress'
import { useWeakLessons } from '@/lib/weakLessons'
import { PAGE_PATH, questionsUrl, subpath } from '@/lib/routes'
import { Bar, MockSummary, Panel, ThisWeek } from './Dashboard'
import { primaryButton, secondaryButton } from '@/components/shared/buttons'
import { PlacementTest } from './PlacementTest'
import { ProgressMenu } from './ProgressMenu'
import { Practice } from './Practice'
import { ScoreTrend } from './ScoreTrend'
import { GOAL_AVERAGE, LEVELS, reportCard, type Measure, type TopicGrade } from '@/data/readiness'
import { useDepth, useRole } from '@/lib/role'
import { Tooltip } from '@/components/questions/MetaIcons'
import { RolePicker } from '@/components/shared/RolePicker'
import { navigate, useLocation } from '@/lib/router'
import { TIER_LABEL } from '@/data/questionMeta'
import { exit } from '@/lib/motion'
import { useGoals } from '@/lib/goals'
import { useStudentName } from '@/lib/student'
import { cn } from '@/lib/utils'

// Progress, the landing page: the next thing to do, practice over time (see data/activity), and
// how ready the student is for the role they're preparing for, from how they've drilled (see
// data/readiness). Low scores themselves are found with the Question Bank's Score filter; this
// page stays high level.

export function ReportCard() {
  const { path } = useLocation()
  return subpath(path, 'report-card') === 'test' ? <PlacementTest /> : <Dashboard />
}

function Dashboard() {
  const progress = useProgress()
  const role = useRole()
  const depth = useDepth()
  const goals = useGoals()
  const card = reportCard(role, depth, progress.drills)
  const weak = useWeakLessons(progress)
  const returning = (['drills', 'sessions', 'conversations', 'mocks'] as const).some(
    (k) => Object.keys(progress[k]).length > 0,
  )
  const first = useStudentName().split(' ')[0]
  // Opening on Progress (or coming in from the welcome screen) starts focus on its greeting, as a
  // question's page does on its title; arriving from the sidebar leaves focus there.
  const title = useRef<HTMLHeadingElement>(null)
  useEffect(() => {
    if (document.activeElement === document.body) title.current?.focus({ preventScroll: true })
  }, [])

  return (
    <div className="report-card mx-auto max-w-[1024px] pt-10 pb-16">
      {/* The role it's tailored to sits top right; the greeting opens the page */}
      <div className="flex items-end justify-end gap-1">
        <div className="min-w-0 max-[700px]:flex-1">
          <RolePicker />
        </div>
        <ProgressMenu />
      </div>
      <h1
        ref={title}
        tabIndex={-1}
        className="page-greeting report-title mt-4 text-[clamp(36px,8vw,60px)] leading-[1.1] font-semibold tracking-tight text-ink-strong"
      >
        {returning ? 'Welcome back' : 'Welcome'}, {first}
      </h1>
      <p className="mt-2 text-[clamp(20px,3.4vw,26px)] leading-snug text-muted">
        {returning ? 'Pick up where you left off.' : 'Start with the next step below.'}
      </p>

      {/* Three groups, set apart by space: today (practice, the next step, this week), where you
          stand (level, score trend, mocks), and what to work on (weak spots, each topic). */}
      <Practice progress={progress} />
      <div className="mt-8 grid gap-x-6 gap-y-8 lg:grid-cols-3">
        <NextStep
          steps={nextSteps(card, progress, role, goals, weak)}
          learner={learnerSummary(card, progress, role, goals, weak)}
        />
        <ThisWeek progress={progress} />
      </div>

      {/* The level for the role, always with what it's based on */}
      <Panel
        id="level-title"
        title="Your level"
        action={<HowItWorks role={role} />}
        className="mt-12"
      >
        <div className="grid gap-x-10 gap-y-5 md:grid-cols-[minmax(0,1fr)_minmax(0,300px)] md:items-center">
          <div className="min-w-0">
            <p className="text-[22px] leading-7 font-semibold text-ink-strong">
              {card.overall.level}
            </p>
            <Ladder
              index={card.overall.levelIndex}
              progress={card.overall.progress}
              className="mt-3"
            />
            {/* The goal is the top level; the others are milestones on the way */}
            <p className="mt-4 max-w-[64ch] text-[13px] leading-normal text-card-body">
              <span className="font-medium text-ink-strong">
                Goal: {LEVELS[LEVELS.length - 1]}.
              </span>{' '}
              {goalText(card.overall)}
            </p>
          </div>
          {/* What the level rests on */}
          <dl className="grid grid-cols-2 gap-6">
            <Gauge
              label="Coverage"
              value={`${Math.round(card.overall.coverage * 100)}%`}
              share={card.overall.coverage}
              detail={`${card.overall.practiced} of ${card.overall.total} always- and usually-asked questions`}
            />
            <Gauge
              label="Strength"
              value={card.overall.strength === null ? '—' : card.overall.strength.toFixed(1)}
              share={(card.overall.strength ?? 0) / 10}
              detail="Average latest score on them"
            />
          </dl>
        </div>
      </Panel>

      <div className="mt-8 grid gap-x-6 gap-y-8 lg:grid-cols-3">
        <ScoreTrend progress={progress} className="lg:col-span-2" />
        <MockSummary progress={progress} />
      </div>

      <WeakSpots weak={weak} />

      <Panel id="topics-title" title="By topic" className="@container mt-8">
        <p className="text-[12px] text-card-body">
          Each topic on your list and its next step toward {LEVELS[LEVELS.length - 1]}.
        </p>
        <div
          aria-hidden="true"
          className={cn('report-topic-head mt-3 pb-2 text-[11.5px] text-muted', TOPIC_COLUMNS)}
        >
          <span>Topic</span>
          <span>Level</span>
          <span>Avg</span>
          <span>To goal</span>
          <span className="text-right">Next step</span>
        </div>
        <ul className="-mb-2 divide-y divide-card-border">
          {card.topics.map((t) => (
            <TopicRow key={t.topic} grade={t} />
          ))}
        </ul>
      </Panel>
    </div>
  )
}

// The one thing to do next (data/nextStep): the AI's pick with why, or the rules' first step.
function NextStep({ steps, learner }: { steps: Step[]; learner: object }) {
  const step = useRecommendedStep(steps, learner)
  return (
    <Panel id="next-title" title="Recommended next step" className="lg:col-span-2">
      <div className="flex h-full flex-wrap items-center justify-between gap-4">
        <div className="min-w-0 flex-[1_1_320px]">
          <p className="text-[18px] leading-6 font-semibold text-ink-strong">{step.title}</p>
          <p className="mt-1 text-[13px] text-card-body">{step.detail}</p>
          {step.reason && (
            <p className="mt-2 text-[13px] text-card-body">
              {step.reason} <span className="text-muted">· Picked by AI</span>
            </p>
          )}
        </div>
        <button
          type="button"
          onClick={() => navigate(step.action.to)}
          className={cn(primaryButton, 'min-h-11 gap-2 px-5 text-[14px]')}
        >
          {step.action.label}
          <ArrowRight className="size-4" strokeWidth={2} />
        </button>
      </div>
    </Panel>
  )
}

// Concepts missed across drills and mock interviews, each with the study session that teaches it.
function WeakSpots({ weak }: { weak: Record<string, string[]> }) {
  const lessons = Object.entries(weak)
  return (
    <Panel id="weak-title" title="Weak spots" className="mt-12">
      <p className="text-[12px] text-card-body">
        {lessons.length
          ? "Ideas you've missed on more than one question. Study them with the tutor."
          : 'Ideas you miss on more than one question show up here, each with the study session that teaches it.'}
      </p>
      {lessons.length > 0 && (
        <ul className="mt-2 divide-y divide-card-border">
          {lessons.map(([lessonId, concepts]) => (
            <li key={lessonId} className="flex flex-wrap items-center justify-between gap-3 py-2.5">
              <span className="min-w-0 text-[13.5px] text-ink">{concepts.join(' · ')}</span>
              <button
                type="button"
                onClick={() => navigate(`${PAGE_PATH.coaching}/${lessonId}`)}
                className={secondaryButton}
              >
                Study it
                <ArrowRight className="size-3.5" strokeWidth={2} />
              </button>
            </li>
          ))}
        </ul>
      )}
    </Panel>
  )
}

// By topic's table columns, shared by its header and rows. A long topic name wraps rather than
// being cut off.
const TOPIC_COLUMNS = 'grid grid-cols-[minmax(9rem,1fr)_132px_56px_minmax(104px,0.5fr)_10rem] gap-4'

// A topic on the list, opening it on Your list. The level, with how many of its always- and
// usually-asked questions you've practiced and how many of its concepts you understand, your
// average on them, then one thing to do: whichever of practicing more or scoring higher is holding
// the topic back, opening Your list on just those questions. A topic with only sometimes-asked
// questions for the role (Comprehensive depth) isn't graded; its action is practicing those.
function TopicRow({ grade: t }: { grade: TopicGrade }) {
  const progress = useProgress()
  const action = topicAction(t, progress.drills)
  const avg = t.graded ? t.strength : null
  const started = t.practiced + t.extraPracticed > 0
  const concepts = useMemo(
    () =>
      conceptsUnderstood(
        CURRICULA[t.topic].flatMap((s) => s.lessons.map((l) => l.id)),
        progress.drills,
        progress.sessions,
      ),
    [t.topic, progress.drills, progress.sessions],
  )
  const noteId = useId()
  return (
    // The topic name is the row's link (stretched over it); the action sits above it. Cells with
    // nothing yet (data-empty) show a dash in the table and drop out of the stacked phone row.
    <li>
      <div
        className={cn(
          'report-topic relative -mx-2 items-center rounded-lg px-2 py-3 transition-colors hover:bg-row',
          TOPIC_COLUMNS,
        )}
      >
        <button
          type="button"
          onClick={() => navigate(questionsUrl({ ...ALL, yours: true, topic: t.topic }))}
          className="min-w-0 text-left text-[14px] font-medium break-words text-ink-strong after:absolute after:inset-0"
        >
          {t.topic}
        </button>
        {/* The milestone reached, with how many of the topic's questions are practiced under it */}
        <span className="min-w-0 text-[13px] font-medium text-ink-strong">
          {!t.graded ? (
            <span className="font-normal text-muted">Not graded</span>
          ) : t.practiced ? (
            t.level
          ) : (
            <span className="font-normal text-muted">Not tested</span>
          )}
          <span className="mt-0.5 block text-[11.5px] font-normal text-muted tabular-nums">
            {t.graded
              ? `${t.practiced} of ${t.total} practiced`
              : `${t.extraPracticed} of ${t.extra} ${TIER_LABEL.sometimes.label.toLowerCase()}`}
          </span>
          {/* Above the row's link, so the note shows on hover as well as on focus */}
          {concepts.total > 0 && (
            <span className="relative z-10 mt-0.5 block text-[11.5px] font-normal text-muted tabular-nums">
              <Tooltip
                id={noteId}
                side="bottom-start"
                wrap
                label="Ideas behind these questions you’ve shown you understand, in a study session or your drills"
              >
                <span
                  tabIndex={0}
                  aria-describedby={noteId}
                  className="rounded-sm underline decoration-dotted underline-offset-2 focus-visible:ring-2 focus-visible:ring-focus focus-visible:outline-none"
                >
                  {concepts.understood} of {concepts.total} concepts understood
                </span>
              </Tooltip>
            </span>
          )}
        </span>
        <span
          data-empty={avg === null ? '' : undefined}
          className="text-[13px] text-ink tabular-nums"
        >
          <span className="sr-only">Average score </span>
          <span aria-hidden="true" className="hidden text-muted">
            Avg{' '}
          </span>
          {avg === null ? (
            <>
              <span aria-hidden="true" className="text-muted">
                —
              </span>
              <span className="sr-only">none yet</span>
            </>
          ) : (
            avg.toFixed(1)
          )}
        </span>
        {started ? (
          <span className="min-w-0">
            <Bar value={t.goalProgress} className="h-1.5" />
            <span className="mt-1 block text-[11.5px] text-muted tabular-nums">
              {Math.round(t.goalProgress * 100)}% to goal
            </span>
          </span>
        ) : (
          <span data-empty="" aria-hidden="true" className="text-[13px] text-muted">
            —
          </span>
        )}
        <span className="relative z-10 justify-self-end">
          {action ? (
            <button
              type="button"
              aria-label={`${action.label}: ${t.topic}`}
              onClick={() => navigate(action.to)}
              className={secondaryButton}
            >
              {action.label}
              <ArrowRight className="size-3.5" strokeWidth={2} />
            </button>
          ) : (
            <span className="flex items-center gap-1 text-[12px] font-medium text-ink-strong">
              <Check className="size-3.5 text-level-easy" strokeWidth={2} />
              Done
            </span>
          )}
        </span>
      </div>
    </li>
  )
}

// How the level is worked out, folded into an info button at the top right of the module.
function HowItWorks({ role }: { role: Role }) {
  const [open, setOpen] = useState(false)
  const rootRef = useRef<HTMLDivElement>(null)
  const panelRef = useRef<HTMLDivElement>(null)
  // It fades out before it unmounts.
  const close = () => exit(panelRef.current, () => setOpen(false))
  useEffect(() => {
    if (!open) return
    const onPointerDown = (e: PointerEvent) => {
      if (!rootRef.current?.contains(e.target as Node)) close()
    }
    const onKeyDown = (e: KeyboardEvent) => e.key === 'Escape' && close()
    document.addEventListener('pointerdown', onPointerDown)
    document.addEventListener('keydown', onKeyDown)
    return () => {
      document.removeEventListener('pointerdown', onPointerDown)
      document.removeEventListener('keydown', onKeyDown)
    }
  }, [open])
  return (
    <div
      ref={rootRef}
      className="relative"
      // Tabbing away closes it, so it never covers what has focus
      onBlur={(e) => {
        if (e.relatedTarget && !e.currentTarget.contains(e.relatedTarget)) close()
      }}
    >
      <button
        type="button"
        aria-label="How your level is worked out"
        aria-expanded={open}
        aria-controls="level-explanation"
        onClick={() => (open ? close() : setOpen(true))}
        className="flex size-8 items-center justify-center rounded-md text-icon-muted transition-colors hover:bg-row hover:text-ink-strong"
      >
        <Info className="size-4" strokeWidth={2} />
      </button>
      {open && (
        <div
          ref={panelRef}
          id="level-explanation"
          role="dialog"
          aria-label="How your level is worked out"
          className="report-explanation wsp-popover absolute top-full right-0 z-30 mt-1.5 w-[340px] space-y-2.5 rounded-xl border border-card-border bg-surface p-4 text-[12.5px] leading-normal text-card-body shadow-lg"
        >
          <p>
            Your level rests on the{' '}
            <span className="font-medium text-ink-strong">always- and usually-asked questions</span>{' '}
            for {role}, the same list Questions opens on.
          </p>
          <p>
            <span className="font-medium text-ink-strong">Coverage</span> is how many of them you’ve
            practiced. <span className="font-medium text-ink-strong">Strength</span> is your average
            latest score on those.
          </p>
          <p>The levels:</p>
          <ul className="space-y-1">
            <li>Analyst: 25% covered, averaging 6+</li>
            <li>Associate: 60% covered, averaging 7.5+</li>
            <li>
              Managing Director: every always-asked question practiced with none under 5, 90% of the
              usually-asked ones, averaging {GOAL_AVERAGE}+ (at Comprehensive depth, also a quarter
              of the sometimes-asked ones)
            </li>
          </ul>
          <p>
            Managing Director is the goal; the others are milestones on the way. Each topic’s next
            step gets you closer to it: practice its questions, then raise your average, then (at
            Comprehensive depth) practice some of its sometimes-asked ones.
          </p>
          <p>
            Each topic gets its level the same way, from its own questions. A topic with only
            sometimes-asked questions for your role isn’t graded.
          </p>
        </div>
      )}
    </div>
  )
}

// The four levels in a row, the current one marked and filled as far as they've come toward the
// next.
function Ladder({
  index,
  progress,
  className,
}: {
  index: number
  progress: number
  className?: string
}) {
  return (
    <ol aria-label="Levels" className={cn('grid grid-cols-4 gap-1.5', className)}>
      {LEVELS.map((l, i) => (
        <li key={l} aria-current={i === index ? 'step' : undefined}>
          <span className="block h-1.5 overflow-hidden rounded-full bg-ink/10">
            {/* Filled one rung after another */}
            <span
              className="meter-fill block h-full rounded-full bg-meter"
              style={
                {
                  '--i': i,
                  width: `${i < index ? 100 : i === index ? Math.max(4, Math.round(progress * 100)) : 0}%`,
                } as React.CSSProperties
              }
            />
          </span>
          <span
            className={cn(
              'mt-1.5 block text-[11.5px]',
              i === index ? 'font-medium text-ink-strong' : 'text-muted',
            )}
          >
            {l}
          </span>
        </li>
      ))}
    </ol>
  )
}

// A figure with a thin bar under it: the number says how it's going, the bar how full.
function Gauge({
  label,
  value,
  share,
  detail,
}: {
  label: string
  value: string
  share: number
  detail: string
}) {
  return (
    <div className="min-w-0">
      <dt className="text-[12px] text-card-body">{label}</dt>
      <dd>
        <span className="block text-[20px] leading-7 font-semibold text-ink-strong tabular-nums">
          {value}
        </span>
        <Bar value={share} className="mt-1.5 h-1.5" />
        <span className="mt-1.5 block text-[11.5px] leading-snug text-muted">{detail}</span>
      </dd>
    </div>
  )
}

// "Left: practice 12 more questions · raise your average to 8.5 (now 5.2)."
// What's left to reach the goal, in the order to do it.
function goalText(m: Measure) {
  if (m.done) return 'You’ve reached it. Keep it fresh with a mock interview.'
  const g = m.toGoal
  const n = (k: number, what: string) => `${k} ${what}${k === 1 ? '' : 's'}`
  const parts = [
    g.more > 0 && `practice ${n(g.more, 'more question')}`,
    g.alwaysLow > 0 && `redo ${n(g.alwaysLow, 'always-asked question')} scored under 5`,
    (m.strength ?? 0) < g.strength &&
      `raise your average to ${g.strength}${m.strength !== null ? ` (now ${m.strength.toFixed(1)})` : ''}`,
    g.extraMore > 0 && `practice ${n(g.extraMore, 'sometimes-asked question')}`,
  ].filter(Boolean) as string[]
  return `Left: ${parts.join(' · ')}.`
}
