import { ArrowRight, Check, Info } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'
import type { Role } from '@/data/curriculum'
import {
  conversationsFor,
  lastScore,
  mockTitle,
  mocksByDate,
  useProgress,
  type DrillRecord,
} from '@/data/progress'
import { findLesson } from '@/data/sessions'
import { sessionStatus } from '@/data/sessionStatus'
import { useWeakLessons } from '@/lib/weakLessons'
import { PAGE_PATH, questionsUrl, subpath, TEST_PATH, type QuestionView } from '@/lib/routes'
import { Bar, MockSummary, Panel, RecentActivity, ThisWeek } from './Dashboard'
import { primaryButton, secondaryButton } from '@/components/shared/buttons'
import { PlacementTest } from './PlacementTest'
import { ProgressMenu } from './ProgressMenu'
import { Practice } from './Practice'
import { ScoreTrend } from './ScoreTrend'
import { questionByNumber, type Question } from '@/data/questions'
import { LEVELS, reportCard, type Measure, type TopicGrade } from '@/data/readiness'
import { useRole } from '@/lib/role'
import { RolePicker } from '@/components/shared/RolePicker'
import { navigate, useLocation } from '@/lib/router'
import { TIER_LABEL } from '@/data/questionMeta'
import { exit } from '@/lib/motion'
import { testItems, TEST_SIZE } from '@/data/placement'
import { nextPlanItem, planApplies } from '@/data/plan'
import { daysUntil, useGoals, type Goals } from '@/lib/goals'
import { cn } from '@/lib/utils'

// Progress, the landing page: the next thing to do, practice over time (see data/activity), and
// how ready the student is for the role they're preparing for, from how they've drilled (see
// data/readiness). Low scores themselves are found with the Question Bank's Score filter; this
// page stays high level.

const ALL: QuestionView = {
  topic: null,
  q: '',
  yours: false,
  tiers: [],
  difficulties: [],
  scores: [],
  tags: [],
  starred: false,
  concept: null,
  page: 1,
}

// A placeholder until sign-in carries the student's own name.
const STUDENT_NAME = 'John Doe'

export function ReportCard() {
  const { path } = useLocation()
  return subpath(path, 'report-card') === 'test' ? <PlacementTest /> : <Dashboard />
}

function Dashboard() {
  const progress = useProgress()
  const role = useRole()
  const goals = useGoals()
  const card = reportCard(role, progress.drills)
  const weak = useWeakLessons(progress)
  const returning = (['drills', 'sessions', 'conversations', 'mocks'] as const).some(
    (k) => Object.keys(progress[k]).length > 0,
  )

  return (
    <div className="report-card mx-auto max-w-[1024px] pt-10 pb-16">
      {/* The role it's tailored to sits top right; the greeting opens the page */}
      <div className="flex items-end justify-end gap-1">
        <div className="min-w-0 max-[700px]:flex-1">
          <RolePicker />
        </div>
        <ProgressMenu />
      </div>
      <h1 className="page-greeting mt-4 text-[clamp(36px,8vw,60px)] leading-[1.1] font-semibold tracking-tight text-ink-strong">
        {returning ? 'Welcome back' : 'Welcome'}, {STUDENT_NAME.split(' ')[0]}
      </h1>
      <p className="mt-2 text-[clamp(20px,3.4vw,26px)] leading-snug text-muted">
        {returning ? 'Pick up where you left off.' : 'Start with the next step below.'}
      </p>

      {/* Practice over time leads, like a usage page; the next step follows */}
      <Practice progress={progress} />

      <div className="mt-8 grid gap-x-6 gap-y-8 lg:grid-cols-3">
        <NextStep step={nextStep(card, progress, role, goals)} />
        <ThisWeek progress={progress} />
      </div>

      {/* The level for the role, always with what it's based on */}
      <Panel
        id="level-title"
        title="Your level"
        action={<HowItWorks role={role} />}
        className="mt-8"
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
              detail={`${card.overall.practiced} of ${card.overall.total} always-asked questions`}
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
      {/* Each card as tall as what's in it; on a first visit both empty cards line up */}
      <div
        className={cn(
          'mt-8 grid gap-x-6 gap-y-8 lg:grid-cols-2',
          [progress.drills, progress.conversations, progress.mocks].some(
            (x) => Object.keys(x).length,
          ) && 'items-start',
        )}
      >
        <RecentActivity progress={progress} />
        <WeakSpots weak={weak} />
      </div>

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

// A topic on the list, opening it on Your list. The level, your average on its always-asked
// questions and how many you've practiced, then one thing to do: whichever of practicing more or
// scoring higher is holding the topic back, opening Your list on just those questions. A topic with
// only frequently-asked questions for the role isn't graded; its action is practicing those.
// Each step opens straight into practice: the first of its questions (in Your list's order, by
// number) with the drill started, browsing Your list filtered to just those, so Next goes to the
// next one and Back to that short list.
type Action = { label: string; to: string; reason?: string }

// The one thing to do next: unfinished work first (the latest mock interview or study session,
// then the placement test), then the study plan's next item, or the placement test once there's an
// interview date to plan for; otherwise the first step on the list toward the goal, otherwise a
// mock interview.
function nextStep(
  card: ReturnType<typeof reportCard>,
  progress: ReturnType<typeof useProgress>,
  role: Role,
  goals: Goals,
): { title: string; detail: string; action: Action } {
  const mock = mocksByDate(progress).find((m) => !m.done)
  const study = Object.values(progress.conversations)
    .sort((a, b) => b.updatedAt - a.updatedAt)
    .map((c) => ({ c, found: findLesson(c.lessonId) }))
    .find(({ found }) => found && sessionStatus(found.lesson, progress) === 'in-progress')
  if (mock && (!study || mock.updatedAt >= study.c.updatedAt))
    return {
      title: `Finish your mock interview: ${mockTitle(mock)}`,
      detail: 'Pick up at the question you were on.',
      action: { label: 'Resume', to: `${PAGE_PATH['mock-interviews']}/${mock.id}` },
    }
  if (study) {
    const { lesson } = study.found!
    const latest = conversationsFor(progress, lesson.id)[0]
    return {
      title: `Finish your study session: ${lesson.title}`,
      detail: 'Continue the conversation where you left it.',
      action: {
        label: 'Continue',
        to: `${PAGE_PATH.coaching}/${lesson.id}?c=${encodeURIComponent(latest?.id ?? study.c.id)}`,
      },
    }
  }
  const test = progress.placement?.role === role ? progress.placement : undefined
  if (test && !test.finishedAt) {
    const items = testItems(test, progress.drills)
    const answered = items.filter((i) => i.result).length
    const asked = items.filter((i) => !i.dropped).length
    return answered
      ? {
          title: 'Finish your placement test',
          detail: `${answered} of ${asked} answered. Pick up where you stopped.`,
          action: { label: 'Resume', to: TEST_PATH },
        }
      : {
          title: 'Take the placement test',
          detail: `${asked} questions from your ${role} list, about an hour.`,
          action: { label: 'Start', to: TEST_PATH },
        }
  }
  const plan = planApplies(progress.plan, role, goals.interviewDate) ? progress.plan! : null
  const item = plan && nextPlanItem(plan, progress)
  if (plan && item) {
    const detail = `From your plan, week ${item.week + 1} of ${plan.weeks.length}.`
    const x = item.kind === 'question' ? questionByNumber(item.id) : null
    if (x)
      return {
        title: x.q,
        detail: `${x.number} · ${detail}`,
        action: { label: 'Start drill', to: `${PAGE_PATH['question-bank']}/${x.number}?drill=1` },
      }
    const lesson = findLesson(item.id)?.lesson
    if (lesson)
      return {
        title: `Study: ${lesson.title}`,
        detail,
        action: { label: 'Study it', to: `${PAGE_PATH.coaching}/${lesson.id}` },
      }
  }
  const days = goals.interviewDate ? daysUntil(goals.interviewDate) : -1
  if (!test && days >= 0)
    return {
      title: 'Take the placement test',
      detail: `${TEST_SIZE} questions from your ${role} list, about an hour. Your plan for the ${days === 1 ? 'day' : `${days} days`} to your interview is built from it.`,
      action: { label: 'Start', to: TEST_PATH },
    }
  for (const t of card.topics) {
    const action = topicAction(t, progress.drills, true)
    if (action)
      return {
        title: `Practice ${t.topic}`,
        detail: action.reason ?? action.label,
        action: { ...action, label: 'Start drill' },
      }
  }
  return {
    title: 'Run a mock interview',
    detail: 'Every topic on your list is at the goal. Test it under interview conditions.',
    action: { label: 'Start', to: `${PAGE_PATH['mock-interviews']}/new` },
  }
}

function NextStep({ step }: { step: ReturnType<typeof nextStep> }) {
  return (
    <Panel id="next-title" title="Next step" className="lg:col-span-2">
      <div className="flex h-full flex-wrap items-center justify-between gap-4">
        <div className="min-w-0 flex-[1_1_320px]">
          <p className="text-[18px] leading-6 font-semibold text-ink-strong">{step.title}</p>
          <p className="mt-1 text-[13px] text-card-body">{step.detail}</p>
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
    <Panel id="weak-title" title="Weak spots">
      <p className="text-[12px] text-card-body">
        {lessons.length
          ? "Ideas you've missed on more than one question. Study them with the tutor."
          : 'Ideas you miss on more than one question show up here, each with the study session that teaches it.'}
      </p>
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
    </Panel>
  )
}
// A topic's next step. By topic opens the Question Bank filtered to those questions; Next step
// (coach) opens the first of them with the Coach drilling it.
function topicAction(
  t: TopicGrade,
  drills: Record<string, DrillRecord>,
  coach = false,
): Action | null {
  const g = t.toGoal
  if (t.done) return null
  const drill = (
    label: string,
    reason: string,
    questions: Question[],
    patch: Partial<QuestionView>,
  ) => {
    const first =
      coach &&
      [...questions].sort((a, b) =>
        a.number.localeCompare(b.number, undefined, { numeric: true }),
      )[0]
    const view = { ...ALL, yours: true, topic: t.topic, ...patch }
    return {
      label,
      reason,
      to: first ? questionsUrl(view, first.number, true) : questionsUrl(view),
    }
  }
  const questions = (n: number) => (n === 1 ? 'question' : 'questions')
  // 1. Practice the always-asked questions not done yet.
  if (g.more > 0)
    return drill(
      `Practice ${g.more}`,
      `${g.more} always-asked ${questions(g.more)} left to practice.`,
      t.untested,
      { tiers: ['must-know'], scores: ['none'] },
    )
  // 2. Raise the average, worst first.
  if (g.needsStrength) {
    if (t.low.length)
      return drill(
        `Redo ${t.low.length} under 5`,
        `${t.low.length} always-asked ${questions(t.low.length)} scored under 5. Redo them to raise your average.`,
        t.low,
        { tiers: ['must-know'], scores: ['0-4'] },
      )
    if (t.mid.length)
      return drill(
        `Redo ${t.mid.length} scored 5–7`,
        `${t.mid.length} always-asked ${questions(t.mid.length)} scored 5–7. Redo them to raise your average.`,
        t.mid,
        { tiers: ['must-know'], scores: ['5-7'] },
      )
    // Everything's 8+ but the average is short: the lowest-scoring one first.
    const lowest = [...t.practicedQuestions].sort(
      (a, b) => (lastScore(drills[a.id]) ?? 0) - (lastScore(drills[b.id]) ?? 0),
    )
    return {
      label: `Raise to ${g.strength}+`,
      reason: `Your average is under ${g.strength}. Start with your lowest score.`,
      to: questionsUrl(
        { ...ALL, yours: true, topic: t.topic, tiers: ['must-know'] },
        coach ? lowest[0]?.number : undefined,
        true,
      ),
    }
  }
  // 3. Practice half the frequently-asked ones.
  if (g.extraMore > 0)
    return drill(
      `Practice ${g.extraMore}`,
      `${g.extraMore} frequently-asked ${questions(g.extraMore)} left to practice.`,
      t.essentialUntested,
      { tiers: ['essential'], scores: ['none'] },
    )
  return null
}

// By topic's table columns, shared by its header and rows. A long topic name wraps rather than
// being cut off.
const TOPIC_COLUMNS = 'grid grid-cols-[minmax(9rem,1fr)_132px_56px_minmax(104px,0.5fr)_10rem] gap-4'

function TopicRow({ grade: t }: { grade: TopicGrade }) {
  const action = topicAction(t, useProgress().drills)
  const avg = t.graded ? t.strength : null
  const started = t.practiced + t.essentialPracticed > 0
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
              ? `${t.practiced} of ${t.total} ${TIER_LABEL['must-know'].label.toLowerCase()}`
              : `${t.essentialPracticed} of ${t.essential} ${TIER_LABEL.essential.label.toLowerCase()}`}
          </span>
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
            <span className="font-medium text-ink-strong">Always-asked questions</span> are the ones
            on your {role} list you’ll almost certainly be asked, the same list Questions opens on.
          </p>
          <p>
            <span className="font-medium text-ink-strong">Coverage</span> is how many of them you’ve
            practiced. <span className="font-medium text-ink-strong">Strength</span> is your average
            latest score on those.
          </p>
          <p>Your level is the lower of what the two support:</p>
          <ul className="space-y-1">
            <li>Analyst: 25% covered, averaging 6+</li>
            <li>Associate: 60% covered, averaging 7.5+</li>
            <li>
              Managing Director: 85% covered, averaging 8.5+, and half your frequently-asked
              questions practiced
            </li>
          </ul>
          <p>
            Managing Director is the goal; the others are milestones on the way. Each topic’s next
            step gets you closer to it: practice its always-asked questions, then raise your
            average, then practice its frequently-asked ones.
          </p>
          <p>
            Each topic gets its level the same way, from its own always-asked questions. A topic
            with none for your role isn’t graded.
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

// "Practice 12 more must-know questions, averaging 6 or better (now 5.2)."
// What's left to reach the goal, in the order to do it.
function goalText(m: Measure) {
  if (m.done) return 'You’ve reached it. Keep it fresh with a mock interview.'
  const g = m.toGoal
  const parts = [
    g.more > 0 && `practice ${g.more} more always-asked ${g.more === 1 ? 'question' : 'questions'}`,
    g.needsStrength &&
      `raise your average to ${g.strength}${m.strength !== null ? ` (now ${m.strength.toFixed(1)})` : ''}`,
    g.extraMore > 0 &&
      `practice ${g.extraMore} frequently-asked ${g.extraMore === 1 ? 'question' : 'questions'}`,
  ].filter(Boolean) as string[]
  const text = `Left: ${parts.join(' · ')}.`
  return text
}
