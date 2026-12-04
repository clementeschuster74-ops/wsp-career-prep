import {
  BankIcon,
  ChartBarIcon,
  ChartLineUpIcon,
  ChatCircleTextIcon,
  FactoryIcon,
  HandshakeIcon,
  IdentificationCardIcon,
  LightningIcon,
  PlayCircleIcon,
  PuzzlePieceIcon,
  ReceiptIcon,
  ScalesIcon,
  TableIcon,
  type Icon as PhosphorIcon,
} from '@phosphor-icons/react'
import { Check } from 'lucide-react'
import type { ReactNode } from 'react'
import { Bar, Panel } from '@/components/report/Dashboard'
import { PlanDialogRoute, PlanLine } from '@/components/report/StudyPlan'
import type { Chapter } from '@/data/curriculum'
import {
  itemPath,
  itemTitle,
  planApplies,
  planStale,
  planWeek,
  unplannedWeek,
  usePlanBuilding,
  weekItems,
} from '@/data/plan'
import type { Progress } from '@/data/progress'
import type { Readiness } from '@/data/readiness'
import { findLesson } from '@/data/sessions'
import { useGoals } from '@/lib/goals'
import { useRole } from '@/lib/role'
import { navigate, navigateFromHome } from '@/lib/router'
import { PLAN_PATH } from '@/lib/routes'
import { cn } from '@/lib/utils'

// Each study session's topic, as a small colourful icon (no box behind it).
const TOPIC: Record<Chapter, [PhosphorIcon, string]> = {
  Accounting: [ReceiptIcon, 'text-accent-violet'],
  'EV / Equity Value / Capital Structure': [ScalesIcon, 'text-accent-teal'],
  Valuation: [ChartBarIcon, 'text-accent-amber'],
  'M&A': [HandshakeIcon, 'text-accent-pink'],
  'LBO / Sponsors': [BankIcon, 'text-accent-blue'],
  'Financial Modeling / Excel Logic': [TableIcon, 'text-accent-purple'],
  'Corporate Finance / Markets': [ChartLineUpIcon, 'text-accent-cyan'],
  Brainteasers: [PuzzlePieceIcon, 'text-accent-fuchsia'],
  'Industry / Deal Judgment': [FactoryIcon, 'text-accent-orange'],
  'Behavioral / Practical Judgment': [IdentificationCardIcon, 'text-accent-indigo'],
}
const icon = (Icon: PhosphorIcon, tint: string) => (
  <Icon size={30} weight="duotone" className={tint} />
)

// A row of a tile's list: its own height, a hairline between rows. The list sits at the top of the
// tile, so one or two rows never stretch over its empty space.
export const FILL_ROW = 'flex border-t border-card-border first:border-t-0'
const ROW =
  'group flex w-full items-center gap-3 rounded-lg px-2 py-1.5 text-left transition-colors hover:bg-row'

// This week: the study plan's current week, one row per thing to do (each study session, the
// week's questions together, each mock interview), done ones ticked green, struck through and
// muted. Five at most; the count of done is the way into the whole plan. Before there's a plan (or
// while it's built or out of date), the plan's own row says what to do, over what to take
// meanwhile: the study sessions for the weak spots, then the next one in each topic, and the next
// mock interview, four rows in all, so the tile is never one lone row.
type WeekRow = {
  key: string
  title: string
  detail: string
  icon: ReactNode
  done: boolean
  to: string
}
const WEEK_ROWS = 5
const UNPLANNED_ROWS = 4
export function ThisWeek({ progress, className }: { progress: Progress; className?: string }) {
  const role = useRole()
  const goals = useGoals()
  const building = usePlanBuilding()
  const plan =
    planApplies(progress.plan, role, goals.interviewDate) && !planStale(progress.plan!, role)
      ? progress.plan!
      : null
  // The plan's own row (PlanLine) takes one of the four when there's an interview to plan for
  const items = plan
    ? weekItems(plan, planWeek(plan), progress)
    : unplannedWeek(role, progress, UNPLANNED_ROWS - (goals.interviewDate ? 1 : 0))
  const questions = items.filter((x) => x.kind === 'question')
  const drilled = questions.filter((x) => x.done).length
  // Sessions, then the questions, then mocks, as the plan orders a week
  const rows: WeekRow[] = [
    ...items
      .filter((x) => x.kind === 'session')
      .map((x) => {
        const found = findLesson(x.id)
        return {
          key: x.id,
          title: found?.lesson.title ?? itemTitle(x),
          detail: 'Study session',
          icon: found ? icon(...TOPIC[found.chapter]) : null,
          done: x.done,
          to: itemPath(x),
        }
      }),
    ...(questions.length
      ? [
          {
            key: 'questions',
            title: `${questions.length} ${questions.length === 1 ? 'question' : 'questions'}`,
            detail: `${drilled} of ${questions.length} drilled`,
            icon: icon(PlayCircleIcon, 'text-accent-cyan'),
            done: drilled === questions.length,
            to: itemPath(questions.find((x) => !x.done) ?? questions[0]),
          },
        ]
      : []),
    ...items
      .filter((x) => x.kind === 'mock')
      .map((x) => ({
        key: x.id,
        title: itemTitle(x),
        detail: 'Mock interview',
        icon: icon(LightningIcon, 'text-accent-amber'),
        done: x.done,
        to: itemPath(x),
      })),
  ].slice(0, WEEK_ROWS)
  const done = rows.filter((x) => x.done).length
  return (
    <Panel
      id="plan-title"
      title="This week"
      // With a plan's rows it needs the height (index.css, .home-grid)
      className={cn(className, plan && !building && rows.length > 0 && 'has-plan')}
      action={
        plan && !building && rows.length > 0 ? (
          <button
            type="button"
            onClick={() => navigate(PLAN_PATH)}
            aria-label={`${done} of ${rows.length} done. View your plan`}
            className="touch-target min-h-0! rounded-full bg-brand-soft px-2.5 py-1 text-[12.5px] font-semibold text-brand tabular-nums transition-colors hover:bg-row"
          >
            {done} of {rows.length} done
          </button>
        ) : undefined
      }
    >
      {!plan && (
        <div className="-mx-2">
          <PlanLine />
        </div>
      )}
      {!building && rows.length > 0 ? (
        <ul className="-mx-2 -mb-1.5 flex flex-col">
          {rows.map((row) => (
            <li key={row.key} className={FILL_ROW}>
              <button
                type="button"
                onClick={() => navigateFromHome(row.to)}
                className={cn(ROW, 'min-h-11')}
              >
                <span aria-hidden="true" className="flex w-8 shrink-0 justify-center">
                  {row.done ? (
                    <span className="flex size-[22px] items-center justify-center rounded-full bg-progress text-surface">
                      <Check className="size-[13px]" strokeWidth={3} />
                    </span>
                  ) : (
                    row.icon
                  )}
                </span>
                <span className="min-w-0 flex-1">
                  <span
                    className={cn(
                      'block text-[15px] leading-5 break-words',
                      row.done
                        ? 'font-medium text-muted line-through'
                        : 'font-semibold text-ink-strong',
                    )}
                  >
                    {row.title}
                  </span>
                  {/* The icon says what kind it is; the words are for screen readers */}
                  <span className="sr-only">
                    , {row.detail}
                    {row.done && ', done'}
                  </span>
                </span>
              </button>
            </li>
          ))}
        </ul>
      ) : (
        !plan &&
        !building && (
          <p className="text-[14px] leading-5 text-card-body">
            Your study sessions show here once you’ve drilled a few questions.
          </p>
        )
      )}
      <PlanDialogRoute />
    </Panel>
  )
}
// From your coach: a note from the student's human coach (not AI Coach). There's no source of
// coach notes yet, so it says none has come.
export function CoachNote({ className }: { className?: string }) {
  return (
    <Panel id="coach-title" title="From your coach" className={className}>
      {/* Empty, it reads like the rows of the tiles beside it: an icon, then what and when */}
      <div className="flex items-center gap-3 py-1.5">
        <span aria-hidden="true" className="flex w-8 shrink-0 justify-center">
          {icon(ChatCircleTextIcon, 'text-accent-indigo')}
        </span>
        <div className="min-w-0 flex-1">
          <p className="text-[15px] leading-5 font-semibold text-ink-strong">
            No note from your coach yet
          </p>
          <p className="text-[13px] leading-[18px] text-card-body">
            When your coach writes to you, you’ll see it here.
          </p>
        </div>
      </div>
    </Panel>
  )
}

// Your progress: how far along each part of being ready is, as Path counts it. Technical is the
// way to Managing Director, Behavioral the milestones done, Mocks the three kinds passed. All
// topics goes to the table of every topic, under the first screen.
export function YourProgress({ r, className }: { r: Readiness; className?: string }) {
  const mocks = Object.values(r.mocks)
  const parts: [string, number][] = [
    ['Technical', r.technical.progress],
    ['Behavioral', r.behavioral.total ? r.behavioral.done / r.behavioral.total : 0],
    ['Mocks', mocks.filter((m) => m.passed).length / mocks.length],
  ]
  return (
    <Panel
      id="goal-title"
      title="Your progress"
      className={className}
      action={
        <button
          type="button"
          onClick={() =>
            // In detail's heading until its cards are drawn, a moment after Home opens
            (
              document.getElementById('topics-title') ?? document.getElementById('progress-title')
            )?.scrollIntoView({
              behavior: matchMedia?.('(prefers-reduced-motion: reduce)').matches
                ? 'auto'
                : 'smooth',
            })
          }
          className="touch-target text-[13.5px] font-medium text-brand hover:underline"
        >
          All topics
        </button>
      }
    >
      <ul className="flex flex-1 flex-col justify-evenly gap-2 pb-1">
        {parts.map(([name, value]) => {
          const pct = Math.round(Math.min(1, Math.max(0, value)) * 100)
          return (
            <li key={name} className="flex items-center gap-3">
              <span className="w-[82px] shrink-0 text-[14.5px] leading-5 font-semibold text-ink-strong">
                {name}
              </span>
              <span role="img" aria-label={`${name}, ${pct}% done`} className="min-w-0 flex-1">
                <Bar value={value} gradient className="h-2.5" />
              </span>
              <span
                aria-hidden="true"
                className="w-[38px] shrink-0 text-right text-[13px] leading-[18px] font-semibold text-ink-strong tabular-nums"
              >
                {pct}%
              </span>
            </li>
          )
        })}
      </ul>
    </Panel>
  )
}
