import { FlameIcon } from '@phosphor-icons/react'
import {
  ArrowRight,
  BookOpen,
  ChartNoAxesColumnIncreasing,
  Check,
  CircleCheck,
  FileText,
  MoveRight,
  Snowflake,
  Star,
  Target,
  UsersRound,
  type LucideIcon,
} from 'lucide-react'
import {
  Fragment,
  useEffect,
  useId,
  useLayoutEffect,
  useMemo,
  useRef,
  useState,
  useSyncExternalStore,
  type CSSProperties,
  type ReactNode,
} from 'react'
import { createPortal } from 'react-dom'
import { suggestionsFor } from '@/components/mock/suggestions'
import { ScoreDot } from '@/components/questions/MetaIcons'
import { Bar, Panel, WeeklyGoal } from '@/components/report/Dashboard'
import { PlacementTest } from '@/components/report/PlacementTest'
import { ProgressMenu } from '@/components/report/ProgressMenu'
import { ByTopic, HowItWorks } from '@/components/report/ReportCard'
import { ScoreTrend } from '@/components/report/ScoreTrend'
import { RolePicker } from '@/components/shared/RolePicker'
import { dayKey, practiceDays, streakState } from '@/data/activity'
import { MOCKS, mockKindOf, mockKindOfSetup, mockResult } from '@/data/behavioral'
import { CHAPTER_SHORT, CURRICULA, chaptersFor, type Role } from '@/data/curriculum'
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
import { useApplications } from '@/data/applications'
import { resumeSteps } from '@/data/resumeSteps'
import { TOP_BAR_END } from '@/data/nav'
import { ALL, useRecommendedStep, type Step } from '@/data/nextStep'
import {
  currentStage,
  STAGE_IDS,
  stageItems,
  stages,
  standing,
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
import { LEVELS, questionsToNext, readiness, type Readiness } from '@/data/readiness'
import { sessionStatus } from '@/data/sessionStatus'
import { useGoals } from '@/lib/goals'
import { exit } from '@/lib/motion'
import { useRole } from '@/lib/role'
import { navigate, useLocation } from '@/lib/router'
import { mockListUrl, PAGE_PATH, PATH_PATH, questionsUrl, subpath } from '@/lib/routes'
import { useStudentName } from '@/lib/student'
import { cn } from '@/lib/utils'
import { AchievementsCard, AllAchievements } from './Achievements'
import { PathMap } from './PathMap'
import { itemName, STAGE_ICON } from './stages'
import { Upcoming } from './Upcoming'

// Home, the landing page (docs/unified-version-plan.md, M5): a dense dashboard, as designed in
// Claude Design (2026-10-24). Under the greeting, one strip with the stage you're on, your level
// and four counts; then three columns: what to do next with the rest of its stage; achievements
// and quick actions; what's coming up (the interview, then application dates) and the weekly goal.
// Your progress follows below the fold: weak spots, mock interviews, the score trend and each
// topic. The practice streak sits in the top bar, as Duolingo shows it. The path has a place of its
// own, Path, in the sidebar, drawn here too.
//
//   /home                Home (old /progress, /report-card links land here)
//   /path                Path: the five stages as a winding map (its own sidebar place)
//   /home/test           the placement test
//   /home/achievements   every achievement

export function Home() {
  const { path } = useLocation()
  const sub = path === PATH_PATH ? 'path' : subpath(path, 'report-card')
  // Each of Home's pages opens at its top (Path then goes to where you are). Braces:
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

// What Home and Path both read: readiness for the role, the path's stages and their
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

// Home's three columns, once the page is wide (672px): Your next step; Quick actions and Achievements;
// Upcoming and the weekly goal. From 576px, two: Your next step beside Quick actions and Upcoming, then the
// weekly goal beside Achievements. Narrower, one column: Your next step, Quick actions, Upcoming, the weekly
// goal, Achievements.
// In three columns the first screen fills the window down to Your progress, which starts just
// below it: the tiles share the height to spare (rows spread out, the week chart grows), so there's
// neither a gap above Your progress nor a card cut off at the bottom.
// A row of Your next step or Quick actions: it takes its share of the card's spare height, with a hairline
// above it (not the first) inset to the text's edges, where the row's hover fill runs wider.
const DIVIDED_ROW =
  'relative flex flex-1 [li+&]:before:absolute [li+&]:before:inset-x-2 [li+&]:before:top-0 [li+&]:before:h-px [li+&]:before:bg-card-border'
const COLUMN = 'contents @2xl:flex @2xl:min-w-0 @2xl:flex-col @2xl:gap-3'

function Overview() {
  const { progress, role, r, path, here, items } = usePath()
  const nextItem = here ? items[here.id].find((x) => !x.done) : undefined
  const returning = (['drills', 'sessions', 'conversations', 'mocks'] as const).some(
    (k) => Object.keys(progress[k]).length > 0,
  )
  const first = useStudentName().split(' ')[0]
  const title = useTitleFocus()
  // The streak goes in the app's top bar: on phones and tablets that's the closed menu bar (the
  // sidebar keeps its right end for it, always in the page), else Home's own top row.
  const bar = usePhone() ? document.getElementById(TOP_BAR_END) : null
  const streak = <PracticeStreak progress={progress} next={nextItem} />

  return (
    <div className="home @container mx-auto pt-8 pb-16">
      <div className="@2xl:flex @2xl:min-h-[calc((100dvh-var(--app-nav-height,0px)-2.5rem)/var(--home-zoom)-2rem)] @2xl:flex-col">
        {/* Who it's for; the streak, the role it's tailored to and the data controls at the right */}
        <div className="flex flex-wrap items-center justify-between gap-x-6 gap-y-3">
          <h1
            ref={title}
            tabIndex={-1}
            className="page-greeting min-w-0 text-[clamp(26px,4vw,32px)] leading-tight font-semibold tracking-tight text-ink-strong outline-none"
          >
            {returning ? 'Welcome back' : 'Welcome'}, {first}
          </h1>
          <div className="flex items-center gap-1 max-[700px]:w-full">
            {bar ? createPortal(streak, bar) : <div className="mr-3">{streak}</div>}
            <div className="min-w-0 max-[700px]:flex-1">
              <RolePicker />
            </div>
            <ProgressMenu />
          </div>
        </div>

        <StatStrip role={role} progress={progress} r={r} path={path} here={here} className="mt-5" />

        <div className="mt-3 grid gap-3 @xl:grid-cols-2 @2xl:flex-1 @2xl:grid-cols-3">
          <div className={COLUMN}>
            <NextStep
              stage={here}
              items={here ? items[here.id] : []}
              progress={progress}
              role={role}
              className="order-1 @xl:row-span-2 @2xl:order-none @2xl:row-span-1 @2xl:flex-1"
            />
          </div>
          <div className={COLUMN}>
            {/* Quick actions up top, beside Your next step, where it's seen first */}
            <QuickActions
              role={role}
              progress={progress}
              className="order-2 @2xl:order-none @2xl:grow"
            />
            <AchievementsCard className="order-5 @2xl:order-none @2xl:grow" />
          </div>
          {/* The row's height, whatever the cards hold: Upcoming's list or form scrolls in its card
              (see Upcoming) and Weekly goal's form fits its own, so the first screen never grows. */}
          <div className={cn(COLUMN, '@2xl:contain-size')}>
            <Upcoming progress={progress} className="order-3 @2xl:order-none" />
            <WeeklyGoal progress={progress} className="order-4 @2xl:order-none @2xl:flex-1" />
          </div>
        </div>
      </div>

      {/* Under the tiles: each card at its own height, so none stretches into empty space */}
      <section aria-labelledby="progress-title" className="mt-10">
        <h2
          id="progress-title"
          className="text-[17px] leading-6 font-semibold tracking-tight text-ink-strong"
        >
          Your progress
        </h2>
        <div className="mt-3 grid items-start gap-3 @4xl:grid-cols-2">
          <div className="flex min-w-0 flex-col gap-3">
            <WeakSpots progress={progress} />
            <MockHistory role={role} progress={progress} />
          </div>
          <ScoreTrend progress={progress} />
          {/* The whole width, where each topic fits on one row of its table */}
          <ByTopic topics={r.card.topics} className="@4xl:col-span-2" />
        </div>
      </section>
      <PageFade />
    </div>
  )
}

// Phones and tablets, where the sidebar is a menu under the app's top bar (index.css).
const PHONE = '(max-width: 900px)'
const onPhoneChange = (changed: () => void) => {
  const media = window.matchMedia?.(PHONE)
  media?.addEventListener('change', changed)
  return () => media?.removeEventListener('change', changed)
}
const usePhone = () =>
  useSyncExternalStore(onPhoneChange, () => window.matchMedia?.(PHONE).matches ?? false)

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

// Path: the five stages as a winding map. It opens where you are: on a stage the address names
// (from Home's strip), else on the step to do next.
function YourPath() {
  const { progress, role, path, here, items } = usePath(PATH_PATH)
  const title = useTitleFocus()
  const next = useNextStep(here, here ? items[here.id] : [], progress, role)
  useEffect(() => {
    const hash = window.location.hash.slice(1)
    const to = hash
      ? document.getElementById(hash)
      : document.querySelector<HTMLElement>('[aria-current="step"]')
    if (to && (hash || to.getBoundingClientRect().bottom > window.innerHeight))
      to.scrollIntoView({ block: hash ? 'start' : 'center' })
  }, [])
  return (
    <div className="page-narrow mx-auto pt-6 pb-16">
      <div className="flex items-center justify-between gap-x-4">
        <h1
          ref={title}
          tabIndex={-1}
          className="text-[28px] leading-9 font-semibold tracking-tight text-ink-strong outline-none"
        >
          Path
        </h1>
        {/* On a phone the picker keeps the title's row, as wide as the row leaves it */}
        <div className="min-w-0 max-[700px]:max-w-60 max-[700px]:flex-1">
          <RolePicker />
        </div>
      </div>
      <div className="mt-6">
        <PathMap
          path={path}
          here={here}
          items={items}
          next={next.id.startsWith('path:') ? next.id.slice('path:'.length) : undefined}
        />
      </div>
      <PageFade />
    </div>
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

// The step to do next, the same on Home and Path: the AI's pick among the unfinished items of the
// stage you're on (server/nextStep, from what you've done), else the first of them; with every
// stage done, a mock interview to keep it fresh. An item's step id is "path:" and its id.
function useNextStep(stage: Stage | null, items: Item[], progress: Progress, role: Role) {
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
  return step
}

// Your next step, one big action: a mock interview in AI Coach on what's left of the stage you're
// on, feedback at the end. A stage of single questions (Your Story, Behavioral Stories) takes them
// all at once; a stage of topics takes the AI's pick among them (useNextStep), up to ten of its
// questions not yet right; Mock Interviews opens the one to pass. Ringed in Prep Cyan, the first
// thing seen. Under it the stage's checklist, spread evenly down the card, where each part stands,
// each part opening on its own.
const MOCK_MAX = 10
function NextStep({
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
  const step = useNextStep(stage, items, progress, role)
  const left = items.filter((x) => !x.done)
  const picked = left.find((x) => `path:${x.id}` === step.id) ?? left[0]
  const whole = stage?.id === 'story' || stage?.id === 'stories'
  const numbers = whole
    ? left.flatMap((x) => x.numbers)
    : (picked?.numbers.slice(0, MOCK_MAX) ?? [])
  const name = !stage || !picked ? '' : whole ? stage.name : itemName(stage.id, picked)
  const to = !stage
    ? PAGE_PATH['mock-interviews']
    : numbers.length
      ? mockListUrl(name, numbers)
      : (picked?.to ?? PATH_PATH)
  const title = !stage ? 'Every stage is done' : numbers.length ? name : (picked?.title ?? name)
  return (
    <Panel id="next-title" title="Your next step" className={className}>
      <button
        type="button"
        onClick={() => navigate(to)}
        // Where the stage stands is in the name; the strip's trail draws it
        aria-label={`Start mock interview: ${title}${stage ? `, ${stage.status}` : ''}`}
        // One line: the name at the left, the call to action in cyan at the right, centred on it
        className="group flex w-full items-center gap-4 rounded-xl border-[1.5px] border-brand bg-brand-soft/60 px-4 py-4 text-left transition-colors hover:bg-brand-soft"
      >
        <span className="min-w-0 flex-1 text-[20px] leading-snug font-semibold tracking-tight text-balance text-ink-strong">
          {title}
        </span>
        <span className="flex shrink-0 items-center gap-1.5 text-[15px] font-semibold whitespace-nowrap text-brand">
          Start mock
          <MoveRight
            aria-hidden="true"
            className="size-4 transition-transform group-hover:translate-x-0.5"
            strokeWidth={2}
          />
        </span>
      </button>
      {/* Under 576px the card stands alone */}
      {stage && items.length > 0 && (
        <ul aria-label={stage.name} className="-mx-2 mt-3 flex flex-1 flex-col @max-xl:hidden">
          {items.slice(0, 5).map((x) => (
            <li key={x.id} className={DIVIDED_ROW}>
              <StageRow stage={stage.id} item={x} />
            </li>
          ))}
        </ul>
      )}
    </Panel>
  )
}

// A part of the stage under Your next step: a check once done (an empty circle until then), its
// name and where it stands. Opens it, like the rows of Quick actions.
function StageRow({ stage, item }: { stage: StageId; item: Item }) {
  return (
    <button
      type="button"
      onClick={() => navigate(item.to)}
      className="flex min-h-11 w-full items-center gap-3 rounded-lg px-2 py-1.5 text-left transition-colors hover:bg-row"
    >
      {item.done ? (
        <span
          role="img"
          aria-label="Done"
          className="flex size-5 shrink-0 items-center justify-center rounded-full bg-progress text-on-ink"
        >
          <Check aria-hidden="true" className="size-3.5" strokeWidth={3.5} />
        </span>
      ) : (
        <span
          aria-hidden="true"
          className="size-5 shrink-0 rounded-full border-[1.5px] border-control-border"
        />
      )}
      <span className="min-w-0 flex-1 text-[15px] break-words text-ink-strong">
        {itemName(stage, item)}
      </span>
      {/* A question shows its band as the icon (none until drilled); a set, how far it's got */}
      {item.band ? (
        item.band !== 'none' && (
          <span className="flex shrink-0 items-center">
            <ScoreDot band={item.band} />
            <span className="sr-only">{item.detail}</span>
          </span>
        )
      ) : (
        <span className="shrink-0 text-[14px] text-card-body tabular-nums">{item.detail}</span>
      )}
    </button>
  )
}

// Where you stand, in one bar under the greeting: the stage you're on as a track (its name under),
// your level (Intern to Managing Director, from your technical drills) with what the next one takes
// and how it's worked out, then four counts on quality and habit, not volume. Each cell has an icon
// over its value, split by hairlines; each opens where it's worked on. The words for the icons are
// in each cell's name, for screen readers.
function StatStrip({
  role,
  progress,
  r,
  path,
  here,
  className,
}: {
  role: Role
  progress: Progress
  r: Readiness
  path: Stage[]
  here: Stage | null
  className?: string
}) {
  const records = Object.values(progress.drills)
  const drilled = records.filter((d) => lastScore(d) !== undefined).length
  const nailed = records.filter((d) => bandOf(lastScore(d)) === 'nailed').length
  const sessions = chaptersFor(role)
    .flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons))
    .filter((l) => sessionStatus(l, progress) === 'complete').length
  const passed = Object.values(progress.mocks).filter((m) => mockResult(role, m).passed).length
  const { technical } = r
  const more = questionsToNext(technical)
  const nextLevel = LEVELS[technical.levelIndex + 1]
  const toNext = technical.done
    ? 'the top level'
    : more
      ? `${more} to ${nextLevel}`
      : `raise your average to reach ${nextLevel}`
  const plural = (n: number, one: string, many: string) => (n === 1 ? one : many)
  const icon = 'size-4.5'
  return (
    <section
      aria-label="Your stats at a glance"
      className={cn(
        // Hairlines are the gaps between cells over the border colour. On a phone the stage and
        // the level each take a row, then the counts two by two; wider, the stage beside the level
        // over the four counts; from 896px, where every count has room for its unit, one row.
        'grid grid-cols-2 gap-px overflow-hidden rounded-xl border border-card-border bg-card-border @xl:grid-cols-4 @4xl:grid-cols-[1.4fr_1.5fr_repeat(4,1fr)]',
        className,
      )}
    >
      <StatCell
        to={here ? `${PATH_PATH}#${here.id}` : PATH_PATH}
        name={
          here
            ? `${here.name}, stage ${path.indexOf(here) + 1} of ${path.length}, ${standing(path).toLowerCase()}`
            : standing(path)
        }
        icon={<StageTrail path={path} here={here} />}
        value={here ? here.name : standing(path)}
        className="col-span-2 @4xl:col-span-1"
      />
      <div
        className="col-span-2 flex min-h-11 flex-col justify-center gap-1 bg-surface px-3 py-2.5 @4xl:col-span-1"
        aria-label={`${technical.level}, ${technical.done ? 'the top level' : more ? `${more} ${more === 1 ? 'question' : 'questions'} to ${nextLevel}` : toNext}`}
      >
        <span className={cn(ICON_SLOT, 'text-icon-muted')}>
          <ChartNoAxesColumnIncreasing aria-hidden="true" className={icon} strokeWidth={1.75} />
          {/* The (i) is taller than the slot: it hangs into the cell's padding, so the value lines up with its neighbours' */}
          <span className="-my-1.5 flex">
            <HowItWorks role={role} />
          </span>
        </span>
        <span className="text-[13px] leading-7 text-card-body">
          <span className={VALUE}>{technical.level}</span>
          {` · ${toNext}`}
        </span>
      </div>
      <StatCell
        to={questionsUrl({ ...ALL, scores: ['shaky', 'almost', 'nailed'] })}
        name={`${drilled} drilled`}
        icon={<Target aria-hidden="true" className={icon} strokeWidth={1.75} />}
        value={drilled}
        unit="drilled"
      />
      <StatCell
        to={questionsUrl({ ...ALL, scores: ['nailed'] })}
        name={`${nailed} nailed`}
        icon={<CircleCheck aria-hidden="true" className={icon} strokeWidth={1.75} />}
        value={nailed}
        unit="nailed"
      />
      <StatCell
        to={PAGE_PATH.coaching}
        name={`${sessions} ${plural(sessions, 'session', 'sessions')}`}
        icon={<BookOpen aria-hidden="true" className={icon} strokeWidth={1.75} />}
        value={sessions}
        unit={plural(sessions, 'session', 'sessions')}
      />
      <StatCell
        to={PAGE_PATH['mock-interviews']}
        name={`${passed} ${plural(passed, 'mock passed', 'mocks passed')}`}
        icon={<UsersRound aria-hidden="true" className={icon} strokeWidth={1.75} />}
        value={passed}
        unit={plural(passed, 'mock passed', 'mocks passed')}
      />
    </section>
  )
}

// A cell's icon slot (22px, room for the stage on the track) and its value line (28px, so a name
// and a number sit on one baseline across the cells).
const ICON_SLOT = 'flex min-h-5.5 items-center'
const VALUE = 'text-[17px] font-semibold text-ink-strong'

// A cell of the bar: its icon over its value, the whole cell opening where it's worked on. A count
// (it has a `unit`) is a 22px number and a quiet 13px unit; at 0 the icon and number go faint.
// `name` is what a screen reader says ("25 drilled"), the value first.
function StatCell({
  to,
  name,
  icon,
  value,
  unit,
  className,
}: {
  to: string
  name?: string
  icon: ReactNode
  value: ReactNode
  unit?: string
  className?: string
}) {
  const zero = value === 0
  return (
    <button
      type="button"
      onClick={() => navigate(to)}
      aria-label={name}
      className={cn(
        'group flex min-h-11 flex-col justify-center gap-1 bg-surface px-3 py-2.5 text-left transition-colors hover:bg-row',
        className,
      )}
    >
      <span
        aria-hidden="true"
        className={cn(
          ICON_SLOT,
          zero ? 'text-icon-faint [&_svg]:text-icon-faint' : 'text-icon-muted',
        )}
      >
        {icon}
      </span>
      <span className="flex flex-wrap items-baseline gap-x-1.5 leading-7">
        <span
          className={cn(
            unit ? 'text-[22px] font-semibold tabular-nums' : VALUE,
            zero ? 'text-muted' : 'text-ink-strong',
            'group-hover:text-brand',
          )}
        >
          {typeof value === 'number' ? value.toLocaleString() : value}
        </span>
        {unit && <span className="text-[13px] text-card-body">{unit}</span>}
      </span>
    </button>
  )
}

// The five stages as a track: a green check once done, the one you're on larger and in Prep Cyan
// (the track fills toward the next as far as the stage has come), the rest muted, the line green
// as far as the stages done.
function StageTrail({ path, here }: { path: Stage[]; here: Stage | null }) {
  return (
    <span className="flex w-full items-center justify-between">
      {path.map((s, i) => {
        const Icon = STAGE_ICON[s.id]
        const current = s.id === here?.id
        const before = path[i - 1]
        return (
          <Fragment key={s.id}>
            {before &&
              (before.id === here?.id ? (
                <Bar value={here.fill} className="h-0.5 flex-1" />
              ) : (
                <span
                  className={cn(
                    'h-0.5 flex-1 rounded-full',
                    before.done ? 'bg-progress' : 'bg-ink/10',
                  )}
                />
              ))}
            {s.done ? (
              <span className="flex size-4.5 shrink-0 items-center justify-center rounded-full bg-progress text-on-ink">
                <Check className="size-3" strokeWidth={3.5} />
              </span>
            ) : (
              <Icon
                size={current ? 22 : 18}
                weight={current ? 'fill' : 'duotone'}
                className={cn('shrink-0', current ? 'text-brand' : 'text-icon-muted')}
              />
            )}
          </Fragment>
        )
      })}
    </span>
  )
}

// Practice streak, in the app's top bar as Duolingo shows it: Scott's flame and the run so far,
// coral once today is practiced, grey until then (and at 0). It opens the details: the run, your
// best, the last seven days as dated tiles (filled when you practiced, a snowflake where a streak
// freeze covered a miss, today outlined until you do), the freezes held and when the next is earned,
// and, unless today's done, a nudge to the next thing on your path. The details are a dialog in the
// top layer (the phone's bar clips what hangs below it), placed under the button and inside the
// window; a click outside, Escape, scrolling or resizing closes it, back on the button.
function PracticeStreak({ progress, next }: { progress: Progress; next?: Item }) {
  const days = useMemo(() => practiceDays(progress), [progress])
  const streak = streakState(days)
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
  const run = `${streak.current === 1 ? 'day' : 'days'} in a row`
  const [open, setOpen] = useState(false)
  const button = useRef<HTMLButtonElement>(null)
  const dialog = useRef<HTMLDialogElement>(null)
  const titleId = useId()
  // Escape and a click outside fade it out first (scrolling or resizing close it at once).
  const dismiss = () => exit(dialog.current, () => dialog.current?.close())
  useLayoutEffect(() => {
    const d = dialog.current
    const b = button.current?.getBoundingClientRect()
    if (!open || !d || !b) return
    if (!d.open) d.showModal()
    // Placed in window pixels, then divided by Home's zoom (index.css), which scales its CSS pixels
    const z = (d as Element & { currentCSSZoom?: number }).currentCSSZoom ?? 1
    const { width, height } = d.getBoundingClientRect()
    d.style.top = `${Math.max(8, Math.min(b.bottom + 6, innerHeight - height - 8)) / z}px`
    d.style.left = `${Math.max(8, Math.min(b.right - width, innerWidth - width - 8)) / z}px`
    const close = () => d.close()
    addEventListener('scroll', close)
    addEventListener('resize', close)
    return () => {
      removeEventListener('scroll', close)
      removeEventListener('resize', close)
    }
  }, [open])
  return (
    <>
      <button
        ref={button}
        type="button"
        aria-haspopup="dialog"
        aria-expanded={open}
        aria-label={`Practice streak, ${streak.current} ${run}, ${doneToday ? 'practiced today' : 'not practiced today'}${streak.freezes ? `, ${freezeCount(streak.freezes)}` : ''}`}
        onClick={() => setOpen(true)}
        className="flex h-11 min-w-11 shrink-0 items-center justify-center gap-1 rounded-full px-1.5 transition-colors hover:bg-row"
      >
        <Flame lit={doneToday} size={26} />
        <span
          className={cn(
            'text-[17px] leading-none font-bold tabular-nums',
            doneToday ? 'text-ink-strong' : 'text-muted',
          )}
        >
          {streak.current}
        </span>
      </button>
      {open && (
        <dialog
          ref={dialog}
          aria-labelledby={titleId}
          className="wsp-popover fixed inset-auto m-0 max-h-[calc(100dvh-16px)] w-[320px] max-w-[calc(100vw-16px)] overflow-y-auto rounded-xl border border-card-border bg-surface p-0 text-ink shadow-lg backdrop:bg-transparent"
          onClick={(e) => e.target === dialog.current && dismiss()}
          onCancel={(e) => {
            e.preventDefault()
            dismiss()
          }}
          onClose={() => {
            setOpen(false)
            button.current?.focus({ preventScroll: true })
          }}
        >
          <div className="px-5 pt-4 pb-5">
            <div className="flex min-h-8 items-center justify-between gap-3">
              <h2 id={titleId} className="text-[14px] font-semibold text-ink-strong">
                Practice streak
              </h2>
              {streak.longest > 0 && (
                <span className="text-[13px] text-card-body tabular-nums">
                  Best: {streak.longest}
                </span>
              )}
            </div>
            <p className="mt-2 flex items-center gap-3">
              <Flame lit={doneToday} size={44} />
              <span className="text-[32px] leading-none font-bold text-ink-strong tabular-nums">
                {streak.current}
              </span>
              <span className="text-[13px] text-card-body">{run}</span>
            </p>
            <ol aria-label="The last seven days" className="mt-4 grid grid-cols-7 gap-1.5">
              {week.map((d) => {
                const key = dayKey(d.getTime())
                const active = days.has(key)
                const frozen = streak.frozen.has(key)
                const isToday = key === today
                return (
                  <li
                    key={key}
                    className="flex flex-col items-center gap-1.5"
                    aria-label={`${d.toLocaleDateString('en-US', { weekday: 'long', month: 'short', day: 'numeric' })}: ${active ? 'practiced' : frozen ? 'missed, a streak freeze kept your streak' : isToday ? 'not yet' : 'missed'}`}
                  >
                    <span
                      aria-hidden="true"
                      className={cn(
                        'text-[12px]',
                        isToday ? 'font-semibold text-ink-strong' : 'text-muted',
                      )}
                    >
                      {d.toLocaleDateString('en-US', { weekday: 'narrow' })}
                    </span>
                    <span
                      aria-hidden="true"
                      className={cn(
                        'flex aspect-square w-full max-w-9 items-center justify-center rounded-lg text-[12px] font-medium tabular-nums',
                        active
                          ? 'bg-progress text-on-ink'
                          : frozen
                            ? 'bg-brand-soft text-brand'
                            : isToday
                              ? 'border-2 border-ink-strong text-ink-strong'
                              : 'border border-card-border bg-page text-muted',
                      )}
                    >
                      {frozen ? <Snowflake className="size-4" strokeWidth={2} /> : d.getDate()}
                    </span>
                  </li>
                )
              })}
            </ol>
            {/* The freezes held, and how many more days in a row earn the next */}
            <p className="mt-4 flex items-center gap-2.5 border-t border-card-border pt-3 text-[14px] text-ink-strong">
              <Snowflake
                aria-hidden="true"
                className={cn('size-5 shrink-0', streak.freezes ? 'text-brand' : 'text-icon-faint')}
                strokeWidth={1.75}
              />
              <span title="A freeze keeps your streak when you miss a day">
                <span className="font-semibold tabular-nums">{streak.freezes}</span>{' '}
                {streak.freezes === 1 ? 'streak freeze' : 'streak freezes'}
                <span className="sr-only">: each one keeps your streak when you miss a day</span>
              </span>
              {streak.toNext > 0 && (
                <span className="ml-auto text-[13px] text-card-body tabular-nums">
                  +1 in {streak.toNext} {streak.toNext === 1 ? 'day' : 'days'}
                </span>
              )}
            </p>
            {!doneToday && next && (
              <button
                type="button"
                onClick={() => {
                  dialog.current?.close()
                  navigate(next.to)
                }}
                className="group mt-4 flex items-center gap-1 text-left text-[13px] font-medium text-brand hover:underline"
              >
                {streak.current
                  ? 'Practice today to keep your streak'
                  : 'Answer a question to start one'}
                <MoveRight
                  aria-hidden="true"
                  className="size-3.5 shrink-0 transition-transform group-hover:translate-x-0.5"
                  strokeWidth={2}
                />
              </button>
            )}
          </div>
        </dialog>
      )}
    </>
  )
}

const freezeCount = (n: number) => `${n} ${n === 1 ? 'streak freeze' : 'streak freezes'}`

// Scott's flame: coral inside once today is practiced, else grey.
function Flame({ lit, size }: { lit: boolean; size: number }) {
  return (
    <FlameIcon
      size={size}
      weight="duotone"
      aria-hidden="true"
      className={cn('icon-duotone shrink-0', lit ? 'text-ink-strong' : 'text-icon-faint')}
      style={
        {
          '--color-icon-fill': lit ? 'var(--color-tier-always)' : 'var(--color-tab)',
        } as CSSProperties
      }
    />
  )
}

// What you started and haven't finished, the most recent: a category's Core or Depth set once some
// but not all of it is drilled, or a study session in progress. Nothing started: none.
function lastUnfinished(role: Role, progress: Progress) {
  const { drills } = progress
  const items: { icon: LucideIcon; title: string; meta: string; at: number; to: string }[] = []
  for (const topic of chaptersFor(role)) {
    for (const tier of SET_TIERS) {
      const xs = setQuestions(role, topic, tier)
      const drilled = xs.filter((x) => drills[x.id])
      if (drilled.length > 0 && drilled.length < xs.length)
        items.push({
          icon: Target,
          title: setName(topic, tier),
          meta: `${drilled.length} of ${xs.length}`,
          at: Math.max(...drilled.map((x) => drills[x.id].at)),
          to: setUrl(topic, tier, tierStart(xs, drills).number, PAGE_PATH['report-card']),
        })
    }
    for (const lesson of CURRICULA[topic].flatMap((s) => s.lessons)) {
      if (sessionStatus(lesson, progress) !== 'in-progress') continue
      const checks = Object.values(progress.sessions[lesson.id] ?? {})
      const talks = Object.values(progress.conversations).filter((c) => c.lessonId === lesson.id)
      // The book icon says it's a study session
      items.push({
        icon: BookOpen,
        title: lesson.title,
        meta: '',
        at: Math.max(0, ...checks.map((c) => c.at), ...talks.map((c) => c.updatedAt)),
        to: `${PAGE_PATH.coaching}/${lesson.id}`,
      })
    }
  }
  return items.sort((a, b) => b.at - a.at)[0] ?? null
}

// Quick actions, one row each with what it opens: back into what you left unfinished (your starred
// questions, or a topic to drill, before anything's started), a mock interview (yours in progress,
// if any), and your resume.
function QuickActions({
  role,
  progress,
  className,
}: {
  role: Role
  progress: Progress
  className?: string
}) {
  const recent = lastUnfinished(role, progress)
  const starred = drillSetQuestions(role, { kind: 'starred' }, progress.starred)
  const ongoing = mocksByDate(progress).find((m) => !m.done)
  // The resume row: the AI picks where the resume goes next (a job being applied to, a bank
  // followed, the interview's bank or the score), from the student model, like Your next step
  const goals = useGoals()
  const apps = useApplications()
  const learner = useMemo(() => learnerModel(role, progress, goals), [role, progress, goals])
  const resume = useRecommendedStep(
    resumeSteps(apps, goals, PAGE_PATH['resume-builder']),
    learner,
    'resume',
  )
  // Each row's second line says only what changes (what you'd resume, how many starred)
  const rows: { icon: LucideIcon; title: string; detail?: string; to: string }[] = [
    recent
      ? {
          icon: recent.icon,
          title: 'Jump back in',
          detail: recent.meta ? `${recent.title} · ${recent.meta}` : recent.title,
          to: recent.to,
        }
      : starred.length
        ? {
            icon: Star,
            title: 'Drill starred',
            detail: `${starred.length} ${starred.length === 1 ? 'question' : 'questions'}`,
            to: drillSetUrl({ kind: 'starred' }, starred[0].number, PAGE_PATH['report-card']),
          }
        : { icon: Target, title: 'Drill a topic', to: PAGE_PATH['question-bank'] },
    ongoing
      ? {
          icon: UsersRound,
          title: 'Resume your mock',
          detail: mockTitle(ongoing),
          to: `${PAGE_PATH['mock-interviews']}/${ongoing.id}`,
        }
      : { icon: UsersRound, title: 'Start a mock', to: `${PAGE_PATH['mock-interviews']}/new` },
    // AI Coach is in the sidebar already; the resume is the other half of being ready
    { icon: FileText, title: resume.title, detail: resume.detail, to: resume.action.to },
  ]
  return (
    <Panel id="quick-title" title="Quick actions" className={className}>
      <ul className="-mx-2 flex flex-1 flex-col">
        {rows.map(({ icon: Icon, title, detail, to }) => (
          <li key={title} className={DIVIDED_ROW}>
            <button
              type="button"
              onClick={() => navigate(to)}
              className="group flex min-h-11 w-full items-center gap-3 rounded-lg px-2 py-1.5 text-left transition-colors hover:bg-row"
            >
              <Icon
                aria-hidden="true"
                className="size-4.5 shrink-0 text-icon-muted"
                strokeWidth={1.75}
              />
              <span className="min-w-0 flex-1">
                <span className="block text-[13.5px] font-medium text-ink-strong">{title}</span>
                {detail && (
                  <span className="block text-[13.5px] break-words text-card-body">{detail}</span>
                )}
              </span>
              <MoveRight
                aria-hidden="true"
                className="size-4 shrink-0 text-icon-muted transition-transform group-hover:translate-x-0.5 group-hover:text-ink-strong"
                strokeWidth={1.75}
              />
            </button>
          </li>
        ))}
      </ul>
    </Panel>
  )
}

// The concepts you keep missing, worst first, each a row that opens one way to fix it: Learn (its
// study session, opened on it) or, once learned there, Test yourself (a short drill on its
// questions). What was missed is in the row's name, for screen readers. Five, then Show all.
const SHOWN = 5
function WeakSpots({ progress, className }: { progress: Progress; className?: string }) {
  const weak = useMemo(
    () => focusAreas(progress.drills, progress.focus, progress.sessions).concepts,
    [progress.drills, progress.focus, progress.sessions],
  )
  const [all, setAll] = useState(false)
  return (
    <Panel id="weak-title" title="Weak spots" className={className}>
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
        <p className="text-[13px] text-card-body">None right now.</p>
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
  const action = w.learned ? 'Test yourself' : 'Learn'
  return (
    <li>
      <button
        type="button"
        onClick={() => navigate(to)}
        // Shaky in a study session alone can make it weak, with no question missed
        aria-label={`${action}: ${w.concept.title}, ${CHAPTER_SHORT[w.concept.topic]}${n > 0 ? `, ${n} missed` : ''}${w.shaky ? ', Shaky in study' : ''}`}
        className="group flex min-h-11 w-full items-center gap-3 rounded-lg px-2 py-2 text-left transition-colors hover:bg-row"
      >
        <span className="min-w-0 flex-1">
          <span className="block text-[13.5px] font-medium break-words text-ink-strong">
            {w.concept.title}
          </span>
          <span className="block text-[12px] break-words text-card-body">
            {CHAPTER_SHORT[w.concept.topic]}
          </span>
        </span>
        <span className="flex shrink-0 items-center gap-1 text-[13px] font-medium text-brand group-hover:underline">
          {action}
          <ArrowRight
            aria-hidden="true"
            className="size-3.5 transition-transform group-hover:translate-x-0.5"
            strokeWidth={2}
          />
        </span>
      </button>
    </li>
  )
}

// Your finished mock interviews, latest first: the three kinds the path counts say Passed or Not
// passed; the rest say how the answers went on average. Each opens its results.
function MockHistory({
  role,
  progress,
  className,
}: {
  role: Role
  progress: Progress
  className?: string
}) {
  const mocks = mocksByDate(progress).filter((m) => m.done)
  const [all, setAll] = useState(false)
  return (
    <Panel id="mocks-title" title="Mock interviews" className={className}>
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
        <p className="text-[13px] text-card-body">None yet.</p>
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
  else if (avg !== undefined) result = bandLabel(avg)
  return (
    <li>
      <button
        type="button"
        onClick={() => navigate(`${PAGE_PATH['mock-interviews']}/${m.id}`)}
        className="group flex w-full items-center gap-3 rounded-lg px-2 py-2 text-left transition-colors hover:bg-row"
      >
        <span className="min-w-0 flex-1">
          <span className="block text-[13.5px] font-medium break-words text-ink-strong">
            {mockTitle(m)}
          </span>
          <span className="block text-[12px] break-words text-card-body">
            {new Date(m.updatedAt).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })}
          </span>
        </span>
        {result && (
          <span
            className={cn(
              'flex shrink-0 items-center gap-1.5 text-[12.5px] font-medium',
              counts && passed ? 'text-ink-strong' : 'text-card-body',
            )}
          >
            {counts ? (
              <ScoreDot band={passed ? 'nailed' : 'none'} />
            ) : (
              avg !== undefined && <ScoreDot band={bandOf(avg)} />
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
