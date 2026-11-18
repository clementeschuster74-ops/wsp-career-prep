import {
  BankIcon,
  ChartBarIcon,
  ChartLineUpIcon,
  FactoryIcon,
  HandshakeIcon,
  IdentificationCardIcon,
  LightningIcon,
  PlayCircleIcon,
  PuzzlePieceIcon,
  ReadCvLogoIcon,
  ReceiptIcon,
  ScalesIcon,
  TableIcon,
  type Icon as PhosphorIcon,
} from '@phosphor-icons/react'
import { ArrowRight, MoveRight, Snowflake } from 'lucide-react'
import {
  useEffect,
  useId,
  useLayoutEffect,
  useMemo,
  useRef,
  useState,
  useSyncExternalStore,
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
import { CHAPTER_SHORT, CURRICULA, chaptersFor, type Chapter, type Role } from '@/data/curriculum'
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
import { forYouSessions } from '@/data/forYou'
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
import { navigateFromHome, useLocation } from '@/lib/router'
import { mockListUrl, PAGE_PATH, PATH_PATH, questionsUrl, subpath } from '@/lib/routes'
import { useStudentName } from '@/lib/student'
import { cn } from '@/lib/utils'
import { HOME_ROW, HOME_ROWS, spreadRows } from './row'
import { useWeakLessons } from '@/lib/weakLessons'
import gradCap from '@/assets/home/grad-cap.webp'
import heroArt from '@/assets/home/next-step-hero.webp'
import { AchievementsCard, AllAchievements } from './Achievements'
import { PathMap } from './PathMap'
import { itemName } from './stages'
import { StreakFlame } from './StreakFlame'
import { Upcoming } from './Upcoming'

// Home, the landing page (docs/unified-version-plan.md, M5): a dense dashboard. Under the greeting,
// one strip with your level and four counts; then what to do, at the left (Your next step, with Up
// next and Weak spots under it), and where you stand in a narrow rail at the right (the weekly
// goal, what's coming up, achievements). Your progress follows below the fold: the score trend,
// mock interviews and each topic. The practice streak sits in the top bar, as Duolingo shows it.
// The path has a place of its own, Path, in the sidebar, drawn here too.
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

// Every card takes its content's height, sized so the first screen fits a laptop window; nothing
// stretches to fill the screen, and nothing fades or is cut off at its edge.

function Overview() {
  const { progress, role, r, here, items } = usePath()
  const nextItem = here ? items[here.id].find((x) => !x.done) : undefined
  const returning = (['drills', 'sessions', 'conversations', 'mocks'] as const).some(
    (k) => Object.keys(progress[k]).length > 0,
  )
  const first = useStudentName().split(' ')[0]
  const title = useTitleFocus()
  const home = useRef<HTMLDivElement>(null)
  const firstScreen = useRef<HTMLDivElement>(null)
  useFitZoom(home, firstScreen)
  // The streak goes in the app's top bar: on phones and tablets that's the closed menu bar (the
  // sidebar keeps its right end for it, always in the page), else Home's own top row.
  const bar = usePhone() ? document.getElementById(TOP_BAR_END) : null
  const streak = <PracticeStreak progress={progress} next={nextItem} />

  return (
    <div ref={home} className="home @container mx-auto pt-5 pb-16">
      {/* At least the window's height (zoom divided back out), so Your progress starts just below
          the first screen rather than peeking in, cut off, at its bottom edge */}
      <div
        ref={firstScreen}
        className="@2xl:min-h-[calc((100dvh-var(--app-nav-height,0px))/var(--home-zoom)-1.25rem)]"
      >
        {/* Who it's for; the streak, the role it's tailored to and the data controls at the right */}
        <div className="flex flex-wrap items-center justify-between gap-x-6 gap-y-3">
          <h1
            ref={title}
            tabIndex={-1}
            className="page-greeting min-w-0 text-[clamp(28px,3.4vw,36px)] leading-tight tracking-tight text-ink-strong outline-none"
          >
            <Sparkle left />
            {/* With no name given, the greeting has none */}
            {returning ? 'Welcome back' : 'Welcome'}
            {first && `, ${first}`}
            <Sparkle />
          </h1>
          <div className="flex items-center gap-2 max-[700px]:w-full">
            {bar ? createPortal(streak, bar) : streak}
            <div className="min-w-0 max-[700px]:flex-1">
              <RolePicker />
            </div>
            <ProgressMenu />
          </div>
        </div>

        <StatStrip progress={progress} role={role} r={r} className="mt-3" />

        {/* What to do leads, at the left: Your next step, with Up next and Weak spots under it.
            Where you stand this week sits in a narrow rail at the right. Both columns end on one
            line whichever is taller: the step's card takes the height the rail leaves over, and
            Achievements, the rail's last card, takes what the left column leaves over. Narrower,
            the rail goes under; on a phone, one column in that order. */}
        <div className="mt-3 grid gap-3 @4xl:grid-cols-[minmax(0,2.4fr)_minmax(0,1fr)]">
          <div className="grid min-w-0 gap-3 @4xl:grid-rows-[1fr_auto]">
            <NextStep
              stage={here}
              items={here ? items[here.id] : []}
              progress={progress}
              role={role}
            />
            <div className="grid gap-3 @xl:grid-cols-2">
              <UpNext role={role} progress={progress} />
              <WeakSpots progress={progress} />
            </div>
          </div>
          <div className="grid min-w-0 content-start gap-3 @xl:grid-cols-2 @4xl:grid-cols-1 @4xl:grid-rows-[auto_auto_1fr] @4xl:content-stretch">
            <WeeklyGoal progress={progress} />
            <Upcoming progress={progress} />
            <AchievementsCard className="@xl:col-span-2 @4xl:col-span-1" />
          </div>
        </div>
      </div>

      {/* Under the tiles: each card at its own height, so none stretches into empty space */}
      <section aria-labelledby="progress-title" className="mt-5">
        <h2
          id="progress-title"
          className="text-[17px] leading-6 font-semibold tracking-tight text-ink-strong"
        >
          Your progress
        </h2>
        {/* The same two columns as above: the trend wide, mock interviews under the rail */}
        <div className="mt-3 grid gap-3 @4xl:grid-cols-[minmax(0,2.4fr)_minmax(0,1fr)]">
          <ScoreTrend progress={progress} />
          <MockHistory role={role} progress={progress} />
          {/* The whole width, where each topic fits on one row of its table */}
          <ByTopic topics={r.card.topics} className="@4xl:col-span-2" />
        </div>
      </section>
    </div>
  )
}

// Home scales up to fill a tall window: the first screen's cards end near its bottom edge rather
// than over an empty band. Up to 1.5, never so far that the rail would drop under (it needs the
// container at 896px, @4xl), and 1 on a phone, at 200% zoom or wherever the cards already fill it.
const RAIL_AT = 896
function useFitZoom(
  home: { current: HTMLDivElement | null },
  firstScreen: { current: HTMLDivElement | null },
) {
  useLayoutEffect(() => {
    const el = home.current
    const first = firstScreen.current
    const frame = el?.parentElement
    if (!el || !first || !frame || typeof ResizeObserver === 'undefined') return
    let zoom = 1
    const set = (next: number) => {
      zoom = next
      el.style.setProperty('--home-zoom', String(zoom))
    }
    // Measured from 1 every time, so the same cards in the same window always get the same zoom:
    // it never goes back and forth between two sizes, and it comes back up when a card gets shorter.
    const fit = () => {
      const last = first.lastElementChild
      if (!last) return
      const scrolled = window.scrollY
      set(1)
      // The cards end 12px above the window's bottom edge
      const limit = window.innerHeight - 12
      const bottom = () => last.getBoundingClientRect().bottom + window.scrollY
      const top = el.getBoundingClientRect().top + window.scrollY
      const style = getComputedStyle(frame)
      const width =
        frame.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight)
      const fits = Math.min((limit - top) / (bottom() - top), width / RAIL_AT, 1.5)
      if (fits > 1) set(Math.floor(fits * 100) / 100)
      // A bigger zoom leaves the text less room, so it rewraps and the cards grow: come down a step
      // at a time until they end inside the window
      while (zoom > 1 && bottom() > limit + 0.5) set(Math.max(1, Math.round(zoom * 100 - 2) / 100))
      // The page was shorter while it was measured at 1
      if (window.scrollY !== scrolled) window.scrollTo(0, scrolled)
    }
    fit()
    const watch = new ResizeObserver(fit)
    watch.observe(frame)
    watch.observe(first)
    // The cards themselves too: the first screen's box has a minimum height, so it can stay the
    // same while they grow
    if (first.lastElementChild) watch.observe(first.lastElementChild)
    window.addEventListener('resize', fit)
    return () => {
      watch.disconnect()
      window.removeEventListener('resize', fit)
      // The next run measures from 1 again
      el.style.removeProperty('--home-zoom')
    }
  }, [home, firstScreen])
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

// The greeting's accent: three short cyan strokes either side of it, mirrored on the left
function Sparkle({ left }: { left?: boolean }) {
  return (
    <svg
      aria-hidden="true"
      viewBox="0 0 24 32"
      className={cn(
        'inline-block h-[0.8em] w-auto -translate-y-[0.35em] text-brand',
        left ? 'mr-2 -scale-x-100' : 'ml-2',
      )}
      fill="none"
      stroke="currentColor"
      strokeWidth="3.5"
      strokeLinecap="round"
    >
      <path d="M8 3l6-1M4 15l12-1M8 27l7 3" />
    </svg>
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
// questions not yet right; Mock Interviews opens the one to pass. The first thing seen: a teal
// card with the name large and a pressable cyan button, the student illustration at the right.
const MOCK_MAX = 10
// Up next's study sessions: the ones you haven't started, those teaching your weak spots first
// (one you're partway through is its Jump back in). The AI picks the one to lead (its own cache).
// Mock interviews start from Your next step, so none here.
const OTHERS = 5
function useStudySteps(role: Role, progress: Progress) {
  const goals = useGoals()
  const weak = useWeakLessons(progress)
  const steps: (Step & { kind: Chapter })[] = forYouSessions(role, progress, weak, 8)
    .filter(({ lesson }) => sessionStatus(lesson, progress) === 'not-started')
    .slice(0, OTHERS)
    .map(({ lesson, chapter }) => ({
      id: `study:${lesson.id}`,
      kind: chapter,
      title: lesson.title,
      detail: weak[lesson.id]?.length ? 'Study session · a weak spot' : 'Study session',
      action: { label: 'Study', to: `${PAGE_PATH.coaching}/${lesson.id}` },
    }))
  const learner = useMemo(() => learnerModel(role, progress, goals), [role, progress, goals])
  const lead = useRecommendedStep(steps, learner, 'others')
  const first = steps.find((x) => x.id === lead?.id)
  return first ? [first, ...steps.filter((x) => x !== first)] : []
}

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
  const name = !stage ? '' : whole || !picked ? stage.name : itemName(stage.id, picked)
  const to = !stage
    ? PAGE_PATH['mock-interviews']
    : numbers.length
      ? mockListUrl(name, numbers)
      : (picked?.to ?? PAGE_PATH['mock-interviews'])
  const title = !stage ? 'Every stage is done' : numbers.length ? name : (picked?.title ?? name)
  return (
    <section
      aria-labelledby="next-title"
      className={cn(
        'next-hero relative isolate flex min-h-52 min-w-0 flex-col justify-center overflow-hidden rounded-card px-6 py-5',
        className,
      )}
    >
      <img
        src={heroArt}
        alt=""
        width={1200}
        height={600}
        decoding="async"
        fetchPriority="high"
        className="next-hero-art pointer-events-none absolute inset-0 -z-10 size-full object-cover object-[right_top]"
      />
      <div className="max-w-[58%] max-[420px]:max-w-none">
        {/* The card's place and its button say it is the next step; the name is for screen readers */}
        <h2 id="next-title" className="sr-only">
          Your next step
        </h2>
        <p className="next-hero-title text-[clamp(28px,3.3vw,42px)] leading-[1.1] text-balance break-words text-white">
          {title}
        </p>
        {numbers.length > 0 && (
          <p className="mt-1.5 text-[14px] font-medium text-white/85">
            Mock interview · {numbers.length} {numbers.length === 1 ? 'question' : 'questions'}
          </p>
        )}
        <button
          type="button"
          onClick={() => navigateFromHome(to)}
          // Where the stage stands is in the name; Path draws it
          aria-label={`Start mock interview: ${title}${stage ? `, ${stage.status}` : ''}`}
          className="button-3d group mt-4 inline-flex min-h-12 items-center gap-2 rounded-2xl px-6 text-[19px] font-extrabold whitespace-nowrap"
        >
          Start mock
          <ArrowRight
            aria-hidden="true"
            className="size-5 transition-transform group-hover:translate-x-0.5"
            strokeWidth={2.75}
          />
        </button>
      </div>
    </section>
  )
}

// Each study session's topic in Up next, as a small colourful icon (no box behind it).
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

// Where you stand, in one bar under the greeting: your level (Intern to Managing Director, from
// your technical drills) with a thick meter toward the next one, what it takes and how it's worked
// out, then four counts on quality and habit, not volume, split by short hairlines; each count opens
// where it's worked on. The stages have their own place, Path.
function StatStrip({
  role,
  progress,
  r,
  className,
}: {
  role: Role
  progress: Progress
  r: Readiness
  className?: string
}) {
  const records = Object.values(progress.drills)
  const drilled = records.filter((d) => lastScore(d) !== undefined).length
  const nailed = records.filter((d) => bandOf(lastScore(d)) === 'nailed').length
  const sessions = chaptersFor(role)
    .flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons))
    .filter((l) => sessionStatus(l, progress) === 'complete').length
  // Only the kinds that count toward Ready, as the mock rows and Path count them.
  const passed = Object.values(progress.mocks).filter(
    (m) => mockKindOf(m) !== null && mockResult(role, m).passed,
  ).length
  const { technical } = r
  const more = questionsToNext(technical)
  const nextLevel = LEVELS[technical.levelIndex + 1]
  const toNext = technical.done
    ? 'the top level'
    : more
      ? `${more} to ${nextLevel}`
      : `raise your average to reach ${nextLevel}`
  const plural = (n: number, one: string, many: string) => (n === 1 ? one : many)
  return (
    <section
      aria-label="Your stats at a glance"
      className={cn(
        // On a phone the level takes a row, then the counts two by two; from 576px the counts in a
        // row under it; from 896px, where every count has room for its unit, one row.
        'grid grid-cols-2 items-center gap-x-2 gap-y-1 rounded-card border border-card-border bg-surface px-4 py-2.5 @xl:grid-cols-4 @4xl:grid-cols-[minmax(0,2.3fr)_repeat(4,auto)]',
        className,
      )}
    >
      <div
        className="col-span-2 flex min-w-0 items-center gap-3 @xl:col-span-4 @4xl:col-span-1 @4xl:pr-4"
        aria-label={`${technical.level}, ${technical.done ? 'the top level' : more ? `${more} ${more === 1 ? 'question' : 'questions'} to ${nextLevel}` : toNext}`}
      >
        <img src={gradCap} alt="" width={64} height={44} className="h-11 w-16 shrink-0" />
        <div className="min-w-0 flex-1">
          <span className="flex items-center gap-1 text-[14px] leading-6 text-card-body">
            <span>
              <span className="text-[17px] font-bold text-ink-strong">{technical.level}</span>
              {` · ${toNext}`}
            </span>
            {/* The (i) is taller than the line: it hangs into the bar's padding */}
            <span className="-my-1 flex">
              <HowItWorks role={role} />
            </span>
          </span>
          <span className="mt-1 flex items-center gap-3">
            <Bar value={technical.progress} className="xp-bar h-2.5 flex-1" />
            {nextLevel && (
              <span className="shrink-0 rounded-full border border-brand px-2.5 text-[12.5px] leading-5 font-semibold text-brand">
                {nextLevel}
              </span>
            )}
          </span>
        </div>
      </div>
      <StatCell
        to={questionsUrl({ ...ALL, scores: ['shaky', 'almost', 'nailed'] })}
        name={`${drilled} drilled`}
        value={drilled}
        unit="drilled"
      />
      <StatCell
        to={questionsUrl({ ...ALL, scores: ['nailed'] })}
        name={`${nailed} nailed`}
        value={nailed}
        unit="nailed"
      />
      <StatCell
        to={PAGE_PATH.coaching}
        name={`${sessions} ${plural(sessions, 'session', 'sessions')}`}
        value={sessions}
        unit={plural(sessions, 'session', 'sessions')}
      />
      <StatCell
        to={PAGE_PATH['mock-interviews']}
        name={`${passed} ${plural(passed, 'mock passed', 'mocks passed')}`}
        value={passed}
        unit={plural(passed, 'mock passed', 'mocks passed')}
      />
    </section>
  )
}

// A count in the bar, the whole cell opening where it's worked on: a big bold number and a quiet
// unit (the words say what it counts, so no icon), faint at 0; a short hairline before it in one
// row. `name` is what a screen reader says ("25 drilled").
function StatCell({
  to,
  name,
  value,
  unit,
}: {
  to: string
  name: string
  value: number
  unit: string
}) {
  return (
    <button
      type="button"
      onClick={() => navigateFromHome(to)}
      aria-label={name}
      className="group relative flex min-h-11 flex-wrap items-baseline gap-x-1.5 rounded-lg px-3 py-1.5 text-left transition-colors hover:bg-row @4xl:flex-nowrap @4xl:px-5 @4xl:before:absolute @4xl:before:inset-y-2 @4xl:before:left-0 @4xl:before:w-px @4xl:before:bg-card-border"
    >
      <span
        className={cn(
          'stat-number text-[26px] leading-8 tabular-nums group-hover:text-brand',
          value === 0 ? 'text-muted' : 'text-ink-strong',
        )}
      >
        {value.toLocaleString()}
      </span>
      <span className="text-[14px] text-card-body">{unit}</span>
    </button>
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
        // No fill behind it on hover: the flame itself lights (and stays lit while its details
        // are open)
        className="group/streak flex h-11 min-w-11 shrink-0 items-center justify-center gap-1 rounded-full px-1.5"
      >
        <StreakFlame lit={doneToday} size={26} run={streak.current} />
        <span
          className={cn(
            'text-[17px] leading-none font-bold tabular-nums transition-colors',
            doneToday
              ? 'text-ink-strong'
              : 'text-muted group-hover/streak:text-ink-strong group-aria-expanded/streak:text-ink-strong',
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
              <StreakFlame lit={doneToday} size={44} run={streak.current} />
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
                  navigateFromHome(next.to)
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

// What you started and haven't finished, the most recent: a category's Core or Depth set once some
// but not all of it is drilled, or a study session in progress. Nothing started: none.
function lastUnfinished(role: Role, progress: Progress) {
  const { drills } = progress
  const items: { title: string; meta: string; at: number; to: string }[] = []
  for (const topic of chaptersFor(role)) {
    for (const tier of SET_TIERS) {
      const xs = setQuestions(role, topic, tier)
      const drilled = xs.filter((x) => drills[x.id])
      if (drilled.length > 0 && drilled.length < xs.length)
        items.push({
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
        title: lesson.title,
        meta: '',
        at: Math.max(0, ...checks.map((c) => c.at), ...talks.map((c) => c.updatedAt)),
        to: `${PAGE_PATH.coaching}/${lesson.id}`,
      })
    }
  }
  return items.sort((a, b) => b.at - a.at)[0] ?? null
}

// A row of Up next: a small colourful icon (no box), its name, and a quiet line under
// it that says what kind of thing it is or only what changes. The whole row opens it; on hover or
// focus a cyan arrow slides in at the right, the invitation to go.
function HomeRow({
  title,
  detail,
  to,
  icon,
}: {
  title: string
  detail?: string
  to: string
  icon: ReactNode
}) {
  return (
    <button type="button" onClick={() => navigateFromHome(to)} className={HOME_ROW}>
      <span aria-hidden="true" className="-my-1.5 flex w-8 shrink-0 justify-center">
        {icon}
      </span>
      <span className="min-w-0 flex-1">
        <span className="block text-[15px] leading-5 font-semibold break-words text-ink-strong">
          {title}
        </span>
        {detail && (
          <span className="block text-[13px] leading-[18px] break-words text-card-body">
            {detail}
          </span>
        )}
      </span>
      <MoveRight
        aria-hidden="true"
        className="size-4 shrink-0 -translate-x-1 text-brand opacity-0 transition-[opacity,translate] duration-200 ease-out group-hover:translate-x-0 group-hover:opacity-100 group-focus-visible:translate-x-0 group-focus-visible:opacity-100 motion-reduce:translate-x-0 motion-reduce:transition-none"
        strokeWidth={2}
      />
    </button>
  )
}

// Up next, under Your next step: the one list of what else to do, each row saying what it opens.
// Back into what you left unfinished (your starred questions, or a topic to drill, before
// anything's started); your mock interview in progress, if any (a new one starts from Your next
// step); study sessions not yet started; and your resume, the other half of being ready. Five rows,
// three on a phone.
const UP_NEXT = 5
const rowIcon = (Icon: PhosphorIcon, tint: string) => (
  <Icon size={30} weight="duotone" className={tint} />
)
function UpNext({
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
  const studies = useStudySteps(role, progress)
  // A phone shows three, so the card ends inside its first screen
  const max = usePhone() ? 3 : UP_NEXT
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
  type Row = { title: string; detail?: string; to: string; icon: ReactNode }
  // Each row's second line says only what changes (what you'd resume, how many starred)
  const first: Row[] = [
    {
      icon: rowIcon(PlayCircleIcon, 'text-accent-cyan'),
      ...(recent
        ? {
            title: 'Jump back in',
            detail: recent.meta ? `${recent.title} · ${recent.meta}` : recent.title,
            to: recent.to,
          }
        : starred.length
          ? {
              title: 'Drill starred',
              detail: `${starred.length} ${starred.length === 1 ? 'question' : 'questions'}`,
              to: drillSetUrl({ kind: 'starred' }, starred[0].number, PAGE_PATH['report-card']),
            }
          : { title: 'Drill a topic', to: PAGE_PATH['question-bank'] }),
    },
    ...(ongoing
      ? [
          {
            icon: rowIcon(LightningIcon, 'text-accent-amber'),
            title: 'Resume your mock',
            detail: mockTitle(ongoing),
            to: `${PAGE_PATH['mock-interviews']}/${ongoing.id}`,
          },
        ]
      : []),
  ]
  const last: Row = {
    icon: rowIcon(ReadCvLogoIcon, 'text-accent-violet'),
    title: resume.title,
    detail: resume.detail,
    to: resume.action.to,
  }
  const rows: Row[] = [
    ...first,
    ...studies.slice(0, Math.max(0, max - first.length - 1)).map((x) => ({
      icon: rowIcon(...TOPIC[x.kind]),
      title: x.title,
      detail: x.detail,
      to: x.action.to,
    })),
    last,
  ]
  return (
    <Panel id="upnext-title" title="Up next" className={className}>
      <ul className={cn(HOME_ROWS, 'flex flex-1 flex-col', spreadRows(rows.length))}>
        {rows.map((row, i) => (
          // A short window drops the last study session, keeping the resume
          <li
            key={row.to}
            className={cn(rows.length === UP_NEXT && i === UP_NEXT - 2 && 'short:hidden')}
          >
            <HomeRow {...row} />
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
          {/* Beside Up next the rows spread over the card's height, so the card isn't left empty
              under them */}
          <ul
            className={cn(
              HOME_ROWS,
              'flex flex-1 flex-col',
              spreadRows(Math.min(weak.length, all ? weak.length : SHOWN)),
            )}
          >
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
        onClick={() => navigateFromHome(to)}
        // The topic, and what was missed, are in the name. Shaky in a study session alone can
        // make it weak, with no question missed
        aria-label={`${action}: ${w.concept.title}, ${CHAPTER_SHORT[w.concept.topic]}${n > 0 ? `, ${n} missed` : ''}${w.shaky ? ', Shaky in study' : ''}`}
        className={HOME_ROW}
      >
        <span className="min-w-0 flex-1 text-[15px] leading-5 font-semibold break-words text-ink-strong">
          {w.concept.title}
        </span>
        <span className="flex shrink-0 items-center gap-1 text-[14px] font-medium text-brand group-hover:underline">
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
        onClick={() => navigateFromHome(`${PAGE_PATH['mock-interviews']}/${m.id}`)}
        className="group flex min-h-11 w-full items-center gap-3 rounded-lg px-2 py-2 text-left transition-colors hover:bg-row"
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
