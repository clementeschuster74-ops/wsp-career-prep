import {
  BookOpenUserIcon,
  ChatsCircleIcon,
  FlameIcon,
  StackIcon,
  TargetIcon,
  UserCheckIcon,
  type Icon as PhosphorIcon,
} from '@phosphor-icons/react'
import { ArrowRight, Check, ChevronDown, ChevronLeft, CircleCheck, MoveRight } from 'lucide-react'
import {
  useEffect,
  useId,
  useLayoutEffect,
  useMemo,
  useRef,
  useState,
  type CSSProperties,
  type ReactNode,
} from 'react'
import { suggestionsFor } from '@/components/mock/suggestions'
import { Bar, Panel, ThisWeek } from '@/components/report/Dashboard'
import { PlacementTest } from '@/components/report/PlacementTest'
import { ProgressMenu } from '@/components/report/ProgressMenu'
import { ByTopic, HowItWorks, Ladder } from '@/components/report/ReportCard'
import { ScoreTrend } from '@/components/report/ScoreTrend'
import { brandButton, quietButton, secondaryButton } from '@/components/shared/buttons'
import { RolePicker } from '@/components/shared/RolePicker'
import { dayKey, practiceDays, streaks } from '@/data/activity'
import { MOCKS, mockKindOf, mockKindOfSetup, mockResult } from '@/data/behavioral'
import {
  CHAPTER_SHORT,
  CURRICULA,
  ICON_FILLS,
  chaptersFor,
  type Chapter,
  type Role,
} from '@/data/curriculum'
import {
  drillSetQuestions,
  drillSetUrl,
  SET_TIERS,
  setName,
  setQuestions,
  setUrl,
  tierStart,
} from '@/data/drillOrder'
import { conceptDrillSet, focusAreas, type WeakConcept } from '@/data/focus'
import { sourceQuestions } from '@/data/mock'
import { learnerModel } from '@/data/learner'
import { ALL, useRecommendedStep, type Step } from '@/data/nextStep'
import {
  currentStage,
  STAGE_IDS,
  stageItems,
  stages,
  type Item,
  type Stage,
  type StageId,
} from '@/data/path'
import {
  lastScore,
  mockTitle,
  mocksByDate,
  useProgress,
  type MockInterview,
  type Progress,
} from '@/data/progress'
import { bandLabel, bandOf } from '@/data/questionMeta'
import { LEVELS, readiness, type Measure, type Readiness } from '@/data/readiness'
import { sessionStatus } from '@/data/sessionStatus'
import { daysUntil, useGoals } from '@/lib/goals'
import { useRole } from '@/lib/role'
import { navigate, useLocation } from '@/lib/router'
import { PAGE_PATH, PATH_PATH, questionsUrl, subpath } from '@/lib/routes'
import { useStudentName } from '@/lib/student'
import { cn } from '@/lib/utils'
import { AchievementsCard, AllAchievements } from './Achievements'

// Home, the landing page (docs/unified-version-plan.md, M5): a dashboard that fits on one screen
// (decided with the student-facing review, 2026-10-17): the practice streak, this week, your level
// and achievements across the top, then the recommended next step, the key numbers and your path
// as a strip of five stages. Scrolling down: what you left unfinished, weak spots, mock
// interviews, the score trend, and each topic at the bottom. The path's checklists have a page of
// their own, Your path.
//
//   /home                Home (old /progress, /report-card links land here)
//   /home/path           Your path: the five stages with their checklists
//   /home/test           the placement test
//   /home/achievements   every achievement

export function Home() {
  const { path } = useLocation()
  const sub = subpath(path, 'report-card')
  // Each of Home's pages opens at its top (Your path then goes to a stage a link names). Braces:
  // Chrome's scrollTo returns a promise, and an effect must return nothing but a cleanup.
  useLayoutEffect(() => {
    window.scrollTo(0, 0)
  }, [sub])
  return sub === 'test' ? (
    <PlacementTest />
  ) : sub === 'achievements' ? (
    <AllAchievements />
  ) : sub === 'path' ? (
    <YourPath />
  ) : (
    <Overview />
  )
}

// What Home and Your path both read: readiness for the role, the path's stages and their
// checklists, and the stage you're on.
function usePath(from?: string) {
  const progress = useProgress()
  const role = useRole()
  const r = readiness(role, progress)
  const path = stages(r, progress.drills)
  const here = currentStage(path)
  const mockTo = useMockLinks(role, progress)
  const items = Object.fromEntries(
    STAGE_IDS.map((id) => [id, stageItems(id, r, progress.drills, mockTo, from)]),
  ) as Record<StageId, Item[]>
  return { progress, role, r, path, here, items }
}

// Focus starts on the page's title when it opens on its own (or from the welcome screen); arriving
// from the sidebar leaves it there.
function useTitleFocus() {
  const title = useRef<HTMLHeadingElement>(null)
  useEffect(() => {
    if (document.activeElement === document.body) title.current?.focus({ preventScroll: true })
  }, [])
  return title
}

function Overview() {
  const { progress, role, r, path, here, items } = usePath()
  const goals = useGoals()
  const nextItem = here ? items[here.id].find((x) => !x.done) : undefined
  const returning = (['drills', 'sessions', 'conversations', 'mocks'] as const).some(
    (k) => Object.keys(progress[k]).length > 0,
  )
  const first = useStudentName().split(' ')[0]
  const title = useTitleFocus()
  const days = goals.interviewDate ? daysUntil(goals.interviewDate) : null

  return (
    <div className="home mx-auto pt-8 pb-16">
      {/* Who it's for, and the role it's tailored to with the data controls at the right */}
      <div className="flex flex-wrap items-end justify-between gap-x-6 gap-y-3">
        <div className="min-w-0">
          <h1
            ref={title}
            tabIndex={-1}
            className="page-greeting text-[clamp(26px,4vw,32px)] leading-tight font-semibold tracking-tight text-ink-strong outline-none"
          >
            {returning ? 'Welcome back' : 'Welcome'}, {first}
          </h1>
          {/* The role is on the picker beside it; this says how long is left */}
          {days !== null && days >= 0 && (
            <p className="mt-1 text-[14px] text-card-body">
              {days === 0
                ? 'Interview today'
                : days === 1
                  ? 'Interview tomorrow'
                  : `Interview in ${days} days`}
            </p>
          )}
        </div>
        <div className="flex items-end gap-1 max-[700px]:w-full">
          <div className="min-w-0 max-[700px]:flex-1">
            <RolePicker />
          </div>
          <ProgressMenu />
        </div>
      </div>

      {/* Without scrolling, a Z in the order things matter (the reading order too). Across the
          top: what to do next, the largest card, then the streak. Down the diagonal to this week,
          then across: the four counts as small squares, ending on your level. Below, a band of
          where you are on the way: the path and achievements. */}
      <div className="mt-6 grid gap-3 md:grid-cols-2 xl:grid-cols-12">
        <UpNext
          stage={here}
          items={here ? items[here.id] : []}
          progress={progress}
          role={role}
          className="md:col-span-2 xl:col-span-7"
        />
        <Streak progress={progress} next={nextItem} className="xl:col-span-5" />
        <ThisWeek progress={progress} className="xl:col-span-4" />
        <Stats role={role} progress={progress} className="xl:col-span-4" />
        <WhereYouStand r={r} path={path} className="xl:col-span-4" />
      </div>
      <div className="mt-8 grid gap-3 xl:grid-cols-12">
        <PathStrip path={path} here={here} className="xl:col-span-9" />
        <AchievementsCard className="xl:col-span-3" />
      </div>

      {/* Scrolling down: what's unfinished and what keeps slipping, mocks, the trend, each topic */}
      <div className="mt-12 grid items-start gap-6 lg:grid-cols-2">
        <JumpBackIn role={role} progress={progress} />
        <WeakSpots progress={progress} />
        <MockHistory role={role} progress={progress} />
        <ScoreTrend progress={progress} />
      </div>
      <ByTopic topics={r.card.topics} className="mt-6" />
      <PageFade />
    </div>
  )
}

// The page fades into the window's bottom edge while there's more below, so a card is never
// sliced there; at the end it rests in the page's bottom padding, over nothing.
function PageFade() {
  return (
    <div
      aria-hidden="true"
      className="pointer-events-none sticky bottom-0 -mb-10 h-10 bg-linear-to-b from-transparent to-page"
    />
  )
}

// Your path: the five stages to ready, each with its checklist. The stage you're on starts open;
// the others fold to a line (a done one says so), opened on demand.
function YourPath() {
  const { progress, role, path, here, items } = usePath(PATH_PATH)
  const title = useTitleFocus()
  const done = path.filter((s) => s.done).length
  // A stage named in the address (from Home's strip) is scrolled to, open
  const { hash } = useLocationHash()
  useEffect(() => {
    if (hash) document.getElementById(hash)?.scrollIntoView({ block: 'start' })
  }, [hash])
  return (
    <div className="page-narrow mx-auto pt-6 pb-16">
      <button
        type="button"
        onClick={() => navigate(PAGE_PATH['report-card'])}
        className={cn(quietButton, 'touch-target -ml-2.5')}
      >
        <ChevronLeft className="size-3.5" strokeWidth={2} />
        Home
      </button>
      <h1
        ref={title}
        tabIndex={-1}
        className="mt-3 text-[28px] leading-9 font-semibold tracking-tight text-ink-strong outline-none"
      >
        Your path
      </h1>
      <p className="mt-1 text-[14px] text-card-body tabular-nums">
        Five stages to ready for {role} · {done} of {path.length} done
      </p>
      <UpNext
        stage={here}
        items={here ? items[here.id] : []}
        progress={progress}
        role={role}
        className="mt-5"
      />
      <ol aria-label="Your path to ready" className="mt-6">
        {path.map((s, i) => (
          <PathStage
            key={s.id}
            stage={s}
            n={i + 1}
            last={i === path.length - 1}
            here={s.id === here?.id}
            items={items[s.id]}
          />
        ))}
      </ol>
      <PageFade />
    </div>
  )
}

// The path on Home as one strip: the five stages left to right on a line (stacked on phones), each
// with where it stands, the one you're on marked. The whole strip opens Your path.
function PathStrip({
  path,
  here,
  className,
}: {
  path: Stage[]
  here: Stage | null
  className?: string
}) {
  const done = path.filter((s) => s.done).length
  return (
    <Panel
      id="path-title"
      title="Your path"
      className={className}
      action={
        <button
          type="button"
          onClick={() => navigate(PATH_PATH)}
          className="group flex items-center gap-1 text-[12.5px] font-medium text-brand hover:underline"
        >
          {done} of {path.length} stages done · Open
          <MoveRight
            aria-hidden="true"
            className="size-3.5 transition-transform group-hover:translate-x-0.5"
            strokeWidth={2}
          />
        </button>
      }
    >
      <ol className="grid gap-2 sm:grid-cols-5 sm:gap-3">
        {path.map((s, i) => {
          const on = s.id === here?.id
          return (
            <li key={s.id} className="relative min-w-0">
              {/* The line to the next stage, behind the circles */}
              {i < path.length - 1 && (
                <span
                  aria-hidden="true"
                  className="absolute top-4 left-8 hidden h-0.5 w-[calc(100%-1.25rem)] bg-card-border sm:block"
                />
              )}
              <button
                type="button"
                onClick={() => navigate(`${PATH_PATH}#${s.id}`)}
                aria-label={`${s.name}: ${s.done ? 'done' : s.status}${on ? ', you’re here' : ''}`}
                className="relative flex w-full items-center gap-3 rounded-lg p-1 text-left transition-colors hover:bg-row sm:flex-col sm:items-start sm:gap-2"
              >
                <StageMark stage={s} n={i + 1} here={on} />
                {/* Full column width, so every stage's meter is the same length */}
                <span className="min-w-0 sm:self-stretch">
                  <span
                    className={cn(
                      'block text-[13px] leading-snug font-semibold',
                      on || s.done ? 'text-ink-strong' : 'text-card-body',
                    )}
                  >
                    {s.name}
                  </span>
                  <span className="block text-[11.5px] leading-snug text-muted tabular-nums">
                    {s.done ? 'Done' : s.status}
                  </span>
                  {/* How far along, as a thin meter */}
                  <Bar value={s.fill} className="mt-1.5 h-1 w-24 sm:w-full" />
                </span>
              </button>
            </li>
          )
        })}
      </ol>
    </Panel>
  )
}

// A stage's circle: a check once done, else its number, filled in for the stage you're on.
function StageMark({ stage, n, here }: { stage: Stage; n: number; here: boolean }) {
  return (
    <span
      className={cn(
        'relative flex size-8 shrink-0 items-center justify-center rounded-full text-[13px] font-semibold tabular-nums',
        stage.done
          ? 'bg-progress text-on-ink'
          : here
            ? 'bg-ink-strong text-on-ink'
            : 'border-2 border-card-border bg-page text-card-body',
      )}
    >
      {stage.done ? <Check className="size-4" strokeWidth={3} aria-label="Done" /> : n}
    </span>
  )
}

// The suggested interview of each kind the Mock Interviews stage counts (the Superday first, for
// a final round), opened at its setup.
function useMockLinks(role: Role, progress: Progress) {
  const { drills, starred } = progress
  return useMemo(() => {
    const lists = { drills, starred }
    const all = suggestionsFor(role, (s) => sourceQuestions(s, role, lists).length, drills).sort(
      (a, b) => Number(b.id === 'superday') - Number(a.id === 'superday'),
    )
    return Object.fromEntries(
      MOCKS.flatMap((k) => {
        const x = all.find((i) => mockKindOfSetup(i.setup) === k)
        return x ? [[k, `${PAGE_PATH['mock-interviews']}/new?start=${x.id}`]] : []
      }),
    )
  }, [role, drills, starred])
}

// Each stage's icon (Phosphor duotone, as on Study's lesson cards), its fill alternating.
const STAGE_ICON: Record<StageId, PhosphorIcon> = {
  story: UserCheckIcon,
  core: TargetIcon,
  depth: StackIcon,
  stories: BookOpenUserIcon,
  mocks: ChatsCircleIcon,
}

// An item's name where it stands alone: a category's Core or Depth set by its set name ("Core
// Valuation"), anything else as it is.
const itemName = (stage: StageId, x: Item) =>
  (stage === 'core' || stage === 'depth') && x.id !== 'depth:average'
    ? setName(x.title as Chapter, stage === 'core' ? 'always' : 'usually')
    : x.title

// The one thing to do next, the largest card: the AI's pick among the unfinished items of the stage
// you're on (server/nextStep, from what you've done), else the first of them; with every stage
// done, a mock interview to keep it fresh. The whole card is the link.
function UpNext({
  stage,
  items,
  progress,
  role,
  className,
}: {
  stage: Stage | null
  items: Item[]
  progress: Progress
  role: Role
  className?: string
}) {
  const goals = useGoals()
  const steps: Step[] = stage
    ? items
        .filter((x) => !x.done)
        .map((x) => ({
          id: `path:${x.id}`,
          title: itemName(stage.id, x),
          detail: x.task,
          action: { label: 'Continue', to: x.to },
        }))
    : []
  const learner = useMemo(() => learnerModel(role, progress, goals), [role, progress, goals])
  const picked: (Step & { reason?: string }) | undefined = useRecommendedStep(steps, learner)
  const step = picked ?? {
    id: 'done',
    title: 'Every stage is done',
    detail: 'Keep it fresh with a mock interview.',
    action: { label: 'Mock interviews', to: PAGE_PATH['mock-interviews'] },
  }
  return (
    <section aria-label="Up next" className={cn('flex min-w-0', className)}>
      <button
        type="button"
        onClick={() => navigate(step.action.to)}
        aria-label={`${step.action.label}: ${step.title}. ${step.detail}`}
        className="group flex w-full flex-col items-start rounded-xl border border-brand/40 bg-brand-soft px-6 pt-5 pb-6 text-left transition-[border-color,box-shadow] hover:border-brand hover:shadow-sm"
      >
        <span className="text-[13px] font-semibold text-brand">
          Up next{picked && stage ? ` · ${stage.name}` : ''}
        </span>
        <span className="mt-2 block text-[24px] leading-tight font-semibold tracking-tight text-balance text-ink-strong">
          {step.title}
        </span>
        <span className="mt-1.5 block text-[14px] text-card-body">{step.detail}</span>
        {step.reason && (
          <span className="mt-3 block text-[13px] leading-normal text-card-body">
            {step.reason} <span className="text-muted">· Picked by AI</span>
          </span>
        )}
        <span aria-hidden="true" className="mt-auto pt-5">
          <span className={cn(brandButton, 'h-10 px-4 text-[13.5px]')}>
            {step.action.label}
            <MoveRight
              className="size-3.5 transition-transform group-hover:translate-x-0.5"
              strokeWidth={2}
            />
          </span>
        </span>
      </button>
    </section>
  )
}

// One stage of the path: a circle on the line (a check once done, else its number, filled in for
// the stage you're on), and beside it the stage as a card with its checklist, each item opening
// where to work on it.
function PathStage({
  stage,
  n,
  last,
  here,
  items,
}: {
  stage: Stage
  n: number
  last: boolean
  here: boolean
  items: Item[]
}) {
  const Icon = STAGE_ICON[stage.id]
  const { hash } = useLocationHash()
  const [open, setOpen] = useState(here || hash === stage.id)
  const list = useId()
  return (
    <li id={stage.id} className={cn('relative flex scroll-mt-6 gap-4', !last && 'pb-4')}>
      {/* The line down to the next stage */}
      {!last && (
        <span
          aria-hidden="true"
          className="absolute top-9 bottom-1 left-[15px] w-0.5 bg-card-border"
        />
      )}
      <StageMark stage={stage} n={n} here={here} />
      <div className="min-w-0 flex-1 rounded-xl border border-card-border bg-surface px-5 py-4">
        {/* On a phone the icon goes and You're here wraps under the text, which keeps its width */}
        <div
          className="flex flex-wrap items-center gap-x-3 gap-y-2"
          style={{ '--color-icon-fill': ICON_FILLS[(n - 1) % 2] } as CSSProperties}
        >
          <Icon
            size={36}
            weight="duotone"
            aria-hidden="true"
            className="icon-duotone shrink-0 text-ink-strong max-sm:hidden"
          />
          <div className="min-w-40 flex-1">
            <h2 className="text-[16px] leading-snug font-semibold text-ink-strong">{stage.name}</h2>
            <p className="mt-0.5 text-[12px] text-card-body">{stage.about}</p>
            <p className="mt-0.5 text-[12px] text-muted tabular-nums">
              {stage.done ? 'Done' : stage.status}
            </p>
          </div>
          {here && (
            <span className="shrink-0 self-start rounded-full bg-brand-soft px-2.5 py-0.5 text-[11.5px] font-medium text-brand">
              You’re here
            </span>
          )}
        </div>
        <button
          type="button"
          aria-expanded={open}
          aria-controls={list}
          onClick={() => setOpen((o) => !o)}
          className="group mt-2 -ml-2 flex min-h-9 items-center gap-1 rounded-lg px-2 text-[12.5px] font-medium text-ink-strong hover:bg-row"
        >
          <ChevronDown
            aria-hidden="true"
            className={cn(
              'size-4 transition-transform motion-reduce:transition-none',
              open && 'rotate-180',
            )}
            strokeWidth={2}
          />
          {open ? 'Hide checklist' : `Show checklist (${items.length})`}
        </button>
        {open && (
          <ul id={list} aria-label={`${stage.name} checklist`} className="mt-1">
            {items.map((x) => (
              <li key={x.id}>
                <ItemRow item={x} />
              </li>
            ))}
          </ul>
        )}
      </div>
    </li>
  )
}

// The address's #fragment (a stage, from Home's strip).
function useLocationHash() {
  const [hash] = useState(() => window.location.hash.slice(1))
  return { hash }
}

// An item as one row of its stage's checklist, the whole row the link: a check on the left (empty
// until done), its title, where it stands on the right, then the arrow.
function ItemRow({ item }: { item: Item }) {
  return (
    <button
      type="button"
      onClick={() => navigate(item.to)}
      aria-label={`${item.title}: ${item.detail}${item.done ? ' (done)' : ''}`}
      className="group -mx-2 flex w-[calc(100%+1rem)] items-center gap-3 rounded-lg px-2 py-2.5 text-left transition-colors hover:bg-row"
    >
      {item.done ? (
        <span
          aria-hidden="true"
          className="flex size-4 shrink-0 items-center justify-center rounded-full bg-progress text-on-ink"
        >
          <Check className="size-2.5" strokeWidth={3.5} />
        </span>
      ) : (
        <CircleCheck
          aria-hidden="true"
          className="size-4 shrink-0 text-icon-faint"
          strokeWidth={2}
        />
      )}
      {/* A long title wraps to a second line rather than being cut off; on a phone where it
          stands goes under it, leaving the title the row's width */}
      <span className="min-w-0 flex-1 sm:flex sm:items-center sm:gap-3">
        <span className="line-clamp-2 text-[14px] leading-snug font-medium text-ink-strong sm:flex-1">
          {item.title}
        </span>
        <span className="block text-[12.5px] whitespace-nowrap text-card-body tabular-nums sm:shrink-0">
          {item.detail}
        </span>
      </span>
      <MoveRight
        aria-hidden="true"
        className="size-4.5 shrink-0 text-icon-muted transition-transform group-hover:translate-x-0.5 group-hover:text-ink-strong"
        strokeWidth={1.75}
      />
    </button>
  )
}

// Where you stand for your role: the level (Intern to Managing Director, from your technical
// drills) on its ladder, and the path's stages done. How it's worked out is behind the info button.
function WhereYouStand({
  r,
  path,
  className,
}: {
  r: Readiness
  path: Stage[]
  className?: string
}) {
  const done = path.filter((s) => s.done).length
  const { technical } = r
  return (
    <Panel
      id="stand-title"
      title="Your level"
      action={<HowItWorks role={r.role} />}
      className={className}
    >
      <p className="text-[22px] leading-7 font-semibold text-ink-strong">
        {r.ready ? LEVELS[LEVELS.length - 1] : technical.level}
      </p>
      <Ladder index={technical.levelIndex} progress={technical.progress} className="mt-3" />
      <p className="mt-3 text-[12px] text-muted tabular-nums">
        {done} of {path.length} stages done.
      </p>
      {/* The goal is the top level; the others are milestones on the way */}
      <p className="mt-1 text-[12.5px] leading-normal text-card-body">
        <span className="font-medium text-ink-strong">Goal: {LEVELS[LEVELS.length - 1]}.</span>{' '}
        {goalText(technical)}
      </p>
    </Panel>
  )
}

// Practice streak: the run so far with Scott's flame (grey at 0), your best, and the last seven
// days as dated tiles (filled when you practiced, today outlined until you do); unless today's
// done, a nudge to the next thing on your path.
function Streak({
  progress,
  next,
  className,
}: {
  progress: Progress
  next?: Item
  className?: string
}) {
  const days = useMemo(() => practiceDays(progress), [progress])
  const streak = streaks(days)
  // The last seven days, today last, as of when Home opened
  const [week] = useState(() =>
    Array.from({ length: 7 }, (_, i) => {
      const d = new Date()
      d.setDate(d.getDate() - (6 - i))
      return d
    }),
  )
  const today = dayKey(week[6].getTime())
  const doneToday = days.has(today)
  return (
    <Panel
      id="streak-title"
      title="Practice streak"
      className={className}
      action={
        streak.longest > 0 && (
          <span className="text-[12px] text-card-body tabular-nums">Best: {streak.longest}</span>
        )
      }
    >
      <p className="flex items-center gap-3">
        <FlameIcon
          size={44}
          weight="duotone"
          aria-hidden="true"
          className={cn(
            'icon-duotone shrink-0',
            streak.current ? 'text-ink-strong' : 'text-icon-faint opacity-60',
          )}
          style={
            {
              '--color-icon-fill': streak.current ? 'var(--color-tier-always)' : 'transparent',
            } as CSSProperties
          }
        />
        <span className="text-[32px] leading-none font-bold text-ink-strong tabular-nums">
          {streak.current}
        </span>
        <span className="text-[13px] text-card-body">
          {streak.current === 1 ? 'day' : 'days'} in a row
        </span>
      </p>
      <ol aria-label="The last seven days" className="mt-auto grid grid-cols-7 gap-1.5 pt-4">
        {week.map((d) => {
          const key = dayKey(d.getTime())
          const active = days.has(key)
          const isToday = key === today
          return (
            <li
              key={key}
              className="flex flex-col items-center gap-1.5"
              aria-label={`${d.toLocaleDateString('en-US', { weekday: 'long', month: 'short', day: 'numeric' })}: ${active ? 'practiced' : isToday ? 'not yet' : 'missed'}`}
            >
              <span
                aria-hidden="true"
                className={cn(
                  'text-[10px]',
                  isToday ? 'font-semibold text-ink-strong' : 'text-muted',
                )}
              >
                {d.toLocaleDateString('en-US', { weekday: 'narrow' })}
              </span>
              <span
                aria-hidden="true"
                className={cn(
                  'flex aspect-square w-full max-w-9 items-center justify-center rounded-lg text-[11px] font-medium tabular-nums',
                  active
                    ? 'bg-progress text-on-ink'
                    : isToday
                      ? 'border-2 border-ink-strong text-ink-strong'
                      : 'border border-card-border bg-page text-muted',
                )}
              >
                {d.getDate()}
              </span>
            </li>
          )
        })}
      </ol>
      {!doneToday && next && (
        <button
          type="button"
          onClick={() => navigate(next.to)}
          className="group mt-4 flex items-center gap-1 text-left text-[13px] font-medium text-brand hover:underline"
        >
          {streak.current ? 'Practice today to keep your streak' : 'Answer a question to start one'}
          <MoveRight
            aria-hidden="true"
            className="size-3.5 shrink-0 transition-transform group-hover:translate-x-0.5"
            strokeWidth={2}
          />
        </button>
      )}
    </Panel>
  )
}

// What you started and haven't finished, most recent first, at most three: a category's Core or
// Depth set once some but not all of it is drilled, a study session in progress; then your starred
// questions as a drill. Nothing started and nothing starred: no card.
function JumpBackIn({ role, progress }: { role: Role; progress: Progress }) {
  const { drills } = progress
  const home = PAGE_PATH['report-card']
  const items: { key: string; title: string; meta: string; at: number; to: string }[] = []
  for (const topic of chaptersFor(role)) {
    for (const tier of SET_TIERS) {
      const xs = setQuestions(role, topic, tier)
      const drilled = xs.filter((x) => drills[x.id])
      if (drilled.length > 0 && drilled.length < xs.length)
        items.push({
          key: `set-${topic}-${tier}`,
          title: setName(topic, tier),
          meta: `Drill · ${drilled.length} of ${xs.length}`,
          at: Math.max(...drilled.map((x) => drills[x.id].at)),
          to: setUrl(topic, tier, tierStart(xs, drills).number, home),
        })
    }
    for (const lesson of CURRICULA[topic].flatMap((s) => s.lessons)) {
      if (sessionStatus(lesson, progress) !== 'in-progress') continue
      const checks = Object.values(progress.sessions[lesson.id] ?? {})
      const talks = Object.values(progress.conversations).filter((c) => c.lessonId === lesson.id)
      items.push({
        key: `study-${lesson.id}`,
        title: lesson.title,
        meta: `Study session · ${CHAPTER_SHORT[topic]}`,
        at: Math.max(0, ...checks.map((c) => c.at), ...talks.map((c) => c.updatedAt)),
        to: `${PAGE_PATH.coaching}/${lesson.id}`,
      })
    }
  }
  const recent = items.sort((a, b) => b.at - a.at).slice(0, 3)
  const starred = drillSetQuestions(role, { kind: 'starred' }, drills, progress.starred)
  if (!recent.length && !starred.length) return null
  return (
    <Panel id="jump-title" title="Jump back in">
      <ul className="-mx-2">
        {recent.map((x) => (
          <li key={x.key}>
            <Tile title={x.title} meta={x.meta} to={x.to} />
          </li>
        ))}
        {starred.length > 0 && (
          <li>
            <Tile
              title="Starred questions"
              meta={`Drill · ${starred.length} ${starred.length === 1 ? 'question' : 'questions'}`}
              to={drillSetUrl({ kind: 'starred' }, starred[0].number, home)}
            />
          </li>
        )}
      </ul>
    </Panel>
  )
}

function Tile({ title, meta, to }: { title: string; meta: string; to: string }) {
  return (
    <button
      type="button"
      onClick={() => navigate(to)}
      className="group flex w-full items-center gap-3 rounded-lg px-2 py-2 text-left transition-colors hover:bg-row"
    >
      <span className="min-w-0 flex-1">
        <span className="block truncate text-[13.5px] font-medium text-ink-strong">{title}</span>
        <span className="block truncate text-[12px] text-card-body">{meta}</span>
      </span>
      <MoveRight
        aria-hidden="true"
        className="size-4 shrink-0 text-icon-muted transition-transform group-hover:translate-x-0.5 group-hover:text-ink-strong"
        strokeWidth={1.75}
      />
    </button>
  )
}

// Four numbers on quality and habit, not volume; each opens what it counts where a page shows it.
function Stats({
  role,
  progress,
  className,
}: {
  role: Role
  progress: Progress
  className?: string
}) {
  const records = Object.values(progress.drills)
  const drilled = records.filter((d) => lastScore(d) !== undefined).length
  const nailed = records.filter((d) => bandOf(lastScore(d)) === 'nailed').length
  const sessions = chaptersFor(role)
    .flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons))
    .filter((l) => sessionStatus(l, progress) === 'complete').length
  const passed = Object.values(progress.mocks).filter((m) => mockResult(role, m).passed).length
  return (
    <section
      aria-label="Statistics"
      className={cn('grid auto-rows-fr grid-cols-2 gap-3', className)}
    >
      <Stat
        value={drilled}
        label="Questions drilled"
        to={questionsUrl({ ...ALL, scores: ['shaky', 'almost', 'nailed'] })}
      />
      <Stat
        value={nailed}
        label="Questions nailed"
        to={questionsUrl({ ...ALL, scores: ['nailed'] })}
      />
      <Stat value={sessions} label="Study sessions completed" to={PAGE_PATH.coaching} />
      <Stat value={passed} label="Mock interviews passed" to={PAGE_PATH['mock-interviews']} />
    </section>
  )
}

function Stat({ value, label, to }: { value: number; label: string; to: string }) {
  return (
    <button
      type="button"
      onClick={() => navigate(to)}
      className="group flex flex-col justify-between gap-2 rounded-xl border border-card-border bg-surface px-4 pt-3 pb-3.5 text-left transition-[border-color,box-shadow] hover:border-card-border-hover hover:shadow-sm"
    >
      <span className="flex w-full items-start justify-between gap-2">
        <span className="text-[26px] leading-tight font-bold text-ink-strong tabular-nums">
          {value.toLocaleString()}
        </span>
        <MoveRight
          aria-hidden="true"
          className="mt-1.5 size-4 shrink-0 text-icon-muted transition-transform group-hover:translate-x-0.5 group-hover:text-ink-strong"
          strokeWidth={1.75}
        />
      </span>
      <span className="text-[13px] leading-snug text-card-body">{label}</span>
    </button>
  )
}

// The concepts you keep missing, worst first, each with one way to fix it: Learn (its study
// session, opened on it) or, once learned there, Test yourself (a short drill on its questions).
// Five, then Show all.
const SHOWN = 5
function WeakSpots({ progress }: { progress: Progress }) {
  const weak = useMemo(
    () => focusAreas(progress.drills, progress.focus, progress.sessions).concepts,
    [progress.drills, progress.focus, progress.sessions],
  )
  const [all, setAll] = useState(false)
  return (
    <Panel
      id="weak-title"
      title="Weak spots"
      action={
        weak.length > 0 && (
          <span className="text-[12px] text-card-body tabular-nums">{weak.length}</span>
        )
      }
    >
      {weak.length ? (
        <>
          <ul className="-mx-2">
            {(all ? weak : weak.slice(0, SHOWN)).map((w) => (
              <WeakRow key={w.concept.id} weak={w} />
            ))}
          </ul>
          {weak.length > SHOWN && (
            <ShowAll all={all} count={weak.length} onToggle={() => setAll((a) => !a)} />
          )}
        </>
      ) : (
        <p className="text-[13px] text-card-body">
          None right now. An idea you miss on more than one question shows up here.
        </p>
      )}
    </Panel>
  )
}

function WeakRow({ weak: w }: { weak: WeakConcept }) {
  const n = w.missedIn.length
  const first = conceptDrillSet(w)[0]
  const to =
    w.learned && first
      ? questionsUrl({ ...ALL, topic: w.concept.topic, concept: w.concept.id }, first.number, true)
      : `${PAGE_PATH.coaching}/${w.concept.lessons[0]}?focus=${encodeURIComponent(w.concept.id)}`
  return (
    <li className="flex items-center gap-3 rounded-lg px-2 py-2">
      <span className="min-w-0 flex-1">
        <span className="block truncate text-[13.5px] font-medium text-ink-strong">
          {w.concept.title}
        </span>
        <span className="block truncate text-[12px] text-card-body">
          {/* Shaky in a study session alone can make it weak, with no question missed */}
          {CHAPTER_SHORT[w.concept.topic]}
          {n > 0 && ` · missed in ${n} ${n === 1 ? 'question' : 'questions'}`}
          {w.shaky ? ' · Shaky in a study session' : ''}
        </span>
      </span>
      <button
        type="button"
        onClick={() => navigate(to)}
        className={cn(secondaryButton, 'shrink-0')}
      >
        {w.learned ? 'Test yourself' : 'Learn'}
        <ArrowRight className="size-3.5" strokeWidth={2} />
      </button>
    </li>
  )
}

// Your finished mock interviews, latest first: the three kinds the path counts say Passed or Not
// passed; the rest say how the answers went on average. Each opens its results.
function MockHistory({ role, progress }: { role: Role; progress: Progress }) {
  const mocks = mocksByDate(progress).filter((m) => m.done)
  const ongoing = mocksByDate(progress).find((m) => !m.done)
  const [all, setAll] = useState(false)
  return (
    <Panel
      id="mocks-title"
      title="Mock interviews"
      action={
        <button
          type="button"
          onClick={() =>
            navigate(`${PAGE_PATH['mock-interviews']}/${ongoing ? ongoing.id : 'new'}`)
          }
          className="text-[12.5px] font-medium text-brand hover:underline"
        >
          {ongoing ? 'Resume' : 'Start one'}
        </button>
      }
    >
      {mocks.length ? (
        <>
          <ul className="-mx-2">
            {(all ? mocks : mocks.slice(0, SHOWN)).map((m) => (
              <MockRow key={m.id} mock={m} role={role} />
            ))}
          </ul>
          {mocks.length > SHOWN && (
            <ShowAll all={all} count={mocks.length} onToggle={() => setAll((a) => !a)} />
          )}
        </>
      ) : (
        <p className="text-[13px] text-card-body">
          None yet. A finished mock interview shows up here, with whether it passed.
        </p>
      )}
    </Panel>
  )
}

function MockRow({ mock: m, role }: { mock: MockInterview; role: Role }) {
  const answers = m.rounds.flatMap((r) => r.answers)
  const counts = mockKindOf(m) !== null
  const { passed } = mockResult(role, m)
  const avg = answers.length ? answers.reduce((n, a) => n + a.score, 0) / answers.length : undefined
  let result: ReactNode = null
  if (counts) result = passed ? 'Passed' : 'Not passed'
  else if (avg !== undefined) result = `${bandLabel(avg)} on average`
  return (
    <li>
      <button
        type="button"
        onClick={() => navigate(`${PAGE_PATH['mock-interviews']}/${m.id}`)}
        className="group flex w-full items-center gap-3 rounded-lg px-2 py-2 text-left transition-colors hover:bg-row"
      >
        <span className="min-w-0 flex-1">
          <span className="block truncate text-[13.5px] font-medium text-ink-strong">
            {mockTitle(m)}
          </span>
          <span className="block truncate text-[12px] text-card-body">
            {new Date(m.updatedAt).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })}{' '}
            · {answers.length} {answers.length === 1 ? 'answer' : 'answers'}
          </span>
        </span>
        {result && (
          <span
            className={cn(
              'flex shrink-0 items-center gap-1.5 text-[12.5px] font-medium',
              counts && passed ? 'text-ink-strong' : 'text-card-body',
            )}
          >
            {counts && (
              <CircleCheck
                aria-hidden="true"
                className={cn('size-4', passed ? 'text-progress' : 'text-icon-faint')}
                strokeWidth={2}
              />
            )}
            {result}
          </span>
        )}
        <MoveRight
          aria-hidden="true"
          className="size-4 shrink-0 text-icon-muted transition-transform group-hover:translate-x-0.5 group-hover:text-ink-strong"
          strokeWidth={1.75}
        />
      </button>
    </li>
  )
}

function ShowAll({ all, count, onToggle }: { all: boolean; count: number; onToggle: () => void }) {
  return (
    <button
      type="button"
      onClick={onToggle}
      className="mt-2 flex h-8 items-center rounded-full px-3 text-[12.5px] font-medium text-ink-strong hover:bg-row"
    >
      {all ? 'Show fewer' : `Show all ${count}`}
    </button>
  )
}

// "Left: practice 12 more questions · bring your average close to Nailed It (now Shaky)."
// What's left to reach the goal, in the order to do it.
function goalText(m: Measure) {
  if (m.done) return 'You’ve reached it. Keep it fresh with a mock interview.'
  const g = m.toGoal
  const n = (k: number, what: string) => `${k} ${what}${k === 1 ? '' : 's'}`
  const parts = [
    g.more > 0 && `practice ${n(g.more, 'more question')}`,
    g.alwaysLow > 0 && `redo ${n(g.alwaysLow, 'always-asked question')} still Shaky`,
    (m.strength ?? 0) < g.strength &&
      `bring your average close to Nailed It${m.strength !== null ? ` (now ${bandLabel(m.strength)})` : ''}`,
  ].filter(Boolean) as string[]
  return `Left: ${parts.join(' · ')}.`
}
