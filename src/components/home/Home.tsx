import { ArrowRight, MoveRight, Snowflake, Target } from 'lucide-react'
import {
  useDeferredValue,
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
import { PlacementTest } from '@/components/report/PlacementTestPage'
import { ProgressMenu } from '@/components/report/ProgressMenu'
import { ByTopic, HowItWorks } from '@/components/report/ReportCard'
import { ScoreTrend } from '@/components/report/ScoreTrend'
import { RolePicker } from '@/components/shared/RolePicker'
import { dayKey, practiceDays, streakState } from '@/data/activity'
import { MOCKS, mockKindOf, mockKindOfSetup, mockResult } from '@/data/behavioral'
import { CHAPTER_SHORT, type Role } from '@/data/curriculum'
import { conceptDrillSet, focusAreas, type WeakConcept } from '@/data/focus'
import { sourceQuestions } from '@/data/mock'
import { learnerModel } from '@/data/learner'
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
  mockTitle,
  mocksByDate,
  useProgress,
  type MockInterview,
  type Progress,
} from '@/data/progress'
import { bandLabel, bandOf } from '@/data/questionMeta'
import { LEVELS, questionsToNext, readiness, type Readiness } from '@/data/readiness'
import { useGoals } from '@/lib/goals'
import { lazyPage } from '@/lib/lazyPage'
import { exit } from '@/lib/motion'
import { useRole } from '@/lib/role'
import { navigateFromHome, useLocation } from '@/lib/router'
import { mockListUrl, PAGE_PATH, PATH_PATH, questionsUrl, subpath } from '@/lib/routes'
import { useStudentName } from '@/lib/student'
import { cn } from '@/lib/utils'
import { HOME_ROW } from './row'
import gradCap from '@/assets/home/grad-cap.webp'
import heroArt from '@/assets/home/hero-character.webp'
import { PathMap } from './PathMap'
import { itemName } from './stages'
import { StreakFlame } from './StreakFlame'
import { CoachNote, ThisWeek, YourProgress } from './HomeTiles'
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

// The achievements (the card under In detail and the page of them all) and the emblems they draw
// are a file of their own: no first screen shows them. The card is asked for when In detail is
// drawn; without its file Home goes on without it.
const achievements = () => import('./Achievements')
const AllAchievements = lazyPage(() => achievements().then((m) => m.AllAchievements))
const AchievementsCard = lazyPage(() => achievements().then((m) => m.AchievementsCard), true)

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
  // In detail's cards start below the first screen in every window, so Home is drawn without
  // them and they follow in the background: the first screen is on the glass, and answers a tap,
  // that much sooner.
  const detail = useDeferredValue(true, false)

  return (
    <div ref={home} className="home @container mx-auto pt-5 pb-16">
      {/* From 896px the first screen is the window's height (zoom divided back out), its tiles
          ending 12px above the bottom edge, so In detail starts just below it */}
      <div
        ref={firstScreen}
        className="flex flex-col @4xl:min-h-[calc((100dvh-var(--app-nav-height,0px))/var(--home-zoom)-1.25rem)] @4xl:pb-3"
      >
        {/* Who it's for at the left; your level, the streak and the data controls at the right */}
        <div className="flex min-h-11 flex-wrap items-center gap-x-5 gap-y-2">
          <h1
            ref={title}
            tabIndex={-1}
            className="page-greeting min-w-0 text-[26px] leading-8 tracking-tight text-ink-strong outline-none"
          >
            <Sparkle left />
            {/* With no name given, the greeting has none */}
            {returning ? 'Welcome back' : 'Welcome'}
            {first && `, ${first}`}
            <Sparkle />
          </h1>
          <div className="ml-auto flex min-w-0 items-center gap-5 max-[700px]:w-full">
            <Level role={role} r={r} />
            {bar ? createPortal(streak, bar) : streak}
            <ProgressMenu />
          </div>
        </div>

        {/* The next step and the coach's note on top; This week down the left, then weak spots,
            the weekly goal, what's coming up and your progress (index.css, .home-grid) */}
        <div className="home-grid mt-3 grow-[var(--tiles-grow,1)]">
          <NextStep
            stage={here}
            items={here ? items[here.id] : []}
            progress={progress}
            role={role}
            className="area-hero"
          />
          <CoachNote className="area-coach" />
          <ThisWeek progress={progress} className="area-week" />
          <WeakSpots progress={progress} className="area-weak" />
          <WeeklyGoal progress={progress} className="area-goal" />
          <Upcoming progress={progress} className="area-coming" />
          <YourProgress r={r} className="area-progress" />
        </div>
      </div>

      {/* Under the tiles: each card at its own height, so none stretches into empty space */}
      <section aria-labelledby="progress-title" className="mt-5">
        <h2
          id="progress-title"
          className="text-[17px] leading-6 font-semibold tracking-tight text-ink-strong"
        >
          In detail
        </h2>
        {/* Two columns: the trend wide, mock interviews beside it; then every topic and the
            achievements, each the whole width */}
        <div className="mt-3 grid gap-3 @4xl:grid-cols-[minmax(0,2.4fr)_minmax(0,1fr)]">
          {detail && (
            <>
              <ScoreTrend progress={progress} />
              <MockHistory role={role} progress={progress} />
              <ByTopic topics={r.card.topics} className="@4xl:col-span-2" />
              <AchievementsCard className="@4xl:col-span-2" />
            </>
          )}
        </div>
      </section>
    </div>
  )
}

// Home scales up to fill a tall window: the first screen's cards end near its bottom edge rather
// than over an empty band. Up to 1.5, never so far that the three columns would drop to two (they
// need the container at 896px, @4xl), and 1 on a phone, at 200% zoom or wherever the cards already
// fill it.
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
      const style = getComputedStyle(frame)
      const width =
        frame.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight)
      // Too narrow for the three columns (a phone): the zoom is 1 whatever the cards measure, so
      // Home is not laid out twice more to find that out.
      if (width <= RAIL_AT) {
        if (zoom !== 1) set(1)
        return
      }
      const scrolled = window.scrollY
      // The tiles at their own height while measured; after, they stretch over what's left
      el.style.setProperty('--tiles-grow', '0')
      set(1)
      // The cards end 12px above the window's bottom edge
      const limit = window.innerHeight - 12
      const bottom = () => last.getBoundingClientRect().bottom + window.scrollY
      const top = el.getBoundingClientRect().top + window.scrollY
      const fits = Math.min((limit - top) / (bottom() - top), width / RAIL_AT, 1.5)
      if (fits > 1) set(Math.floor(fits * 100) / 100)
      // A bigger zoom leaves the text less room, so it rewraps and the cards grow: come down a step
      // at a time until they end inside the window
      while (zoom > 1 && bottom() > limit + 0.5) set(Math.max(1, Math.round(zoom * 100 - 2) / 100))
      el.style.removeProperty('--tiles-grow')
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
    // The tiles stretch to the window, so a tile's content can change (data arriving, a font
    // swapping in) with no size change to observe: measure again after it, once a frame
    let pending = 0
    let live = true
    const later = () => {
      if (!live) return
      cancelAnimationFrame(pending)
      pending = requestAnimationFrame(fit)
    }
    const changed = new MutationObserver(later)
    changed.observe(first, { childList: true, subtree: true, characterData: true })
    void document.fonts?.ready.then(later)
    window.addEventListener('resize', fit)
    return () => {
      watch.disconnect()
      live = false
      changed.disconnect()
      cancelAnimationFrame(pending)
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
        'next-hero relative isolate flex min-h-42 min-w-0 flex-col justify-center overflow-hidden rounded-card px-6 py-5 @4xl:min-h-[200px]',
        className,
      )}
    >
      <img
        src={heroArt}
        alt=""
        width={1774}
        height={887}
        decoding="async"
        fetchPriority="high"
        className="next-hero-art pointer-events-none absolute inset-0 -z-10 size-full object-cover object-[right_top]"
      />
      <div className="max-w-[58%] max-[420px]:max-w-none">
        {/* Says what the card is, over the name of the step */}
        <h2
          id="next-title"
          className="next-hero-label mb-1.5 text-[14px] leading-5 font-semibold text-white/80"
        >
          Your next step
        </h2>
        <p className="next-hero-title text-[clamp(28px,3.3vw,42px)] leading-[1.1] text-balance break-words text-white">
          {title}
        </p>
        {stage?.id === 'story' && (
          <p className="mt-2 hidden max-w-[30ch] text-[15px] leading-[21px] text-white/85 @4xl:block">
            Build a clear, confident story for interviews, and back it up with the skills and reps
            to win.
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

// Your level, in Home's top bar: the cap, the level (Intern to Managing Director, from your
// technical drills), how it's worked out, and a small bar toward the next one. What the next
// level takes is said to screen readers.
function Level({ role, r }: { role: Role; r: Readiness }) {
  const { technical } = r
  const more = questionsToNext(technical)
  const nextLevel = LEVELS[technical.levelIndex + 1]
  return (
    <section
      aria-label={`Your level: ${technical.level}, ${technical.done ? 'the top level' : more ? `${more} ${more === 1 ? 'question' : 'questions'} to ${nextLevel}` : `raise your average to reach ${nextLevel}`}`}
      className="flex w-52 min-w-0 shrink items-center gap-2 max-[700px]:flex-1"
    >
      <img src={gradCap} alt="" width={64} height={44} className="h-11 w-16 shrink-0" />
      <div className="min-w-0 flex-1">
        <span className="flex items-center gap-1 text-[14px] leading-6">
          <span className="text-[17px] font-semibold whitespace-nowrap text-ink-strong">
            {technical.level}
          </span>
          {/* The (i) is taller than the line: it hangs past it */}
          <span className="-my-1 flex">
            <HowItWorks role={role} />
          </span>
        </span>
        <Bar value={technical.progress} gradient className="mt-1 h-2.5" />
      </div>
    </section>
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
    // Measured only once open: read while closed, it laid Home out on every mount for nothing.
    const b = open && button.current?.getBoundingClientRect()
    if (!d || !b) return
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
        aria-label={`Practice streak, ${TOP_BAR_FLAME} days in a row`}
        onClick={() => setOpen(true)}
        // No fill behind it on hover: the flame itself lights (and stays lit while its details
        // are open)
        className="group/streak flex h-11 min-w-11 shrink-0 items-center justify-center gap-1 rounded-full px-1.5"
      >
        {/* Always the lit fire of an 84-day run, and 84 beside it */}
        <StreakFlame lit size={26} run={TOP_BAR_FLAME} />
        <span className="stat-number text-[17px] leading-none text-ink-strong tabular-nums">
          {TOP_BAR_FLAME}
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
              <span className="stat-number text-[32px] leading-none text-ink-strong tabular-nums">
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
                          ? 'streak-day font-semibold'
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

// The top bar always shows an 84-day streak, its lit fire and the number, for every student (chosen
// 2026-11-21, a fixed display, not the student's run). The details it opens keep the real streak.
const TOP_BAR_FLAME = 84

// The concepts you keep missing, worst first, each a row that opens one way to fix it: its study
// session, opened on it, or, once learned there, a short drill on its questions. What it opens and
// what was missed are in the row's name, for screen readers. Three at most, at the top of the card.
const SHOWN = 5
const WEAK_SHOWN = 3
function WeakSpots({ progress, className }: { progress: Progress; className?: string }) {
  const weak = useMemo(
    () => focusAreas(progress.drills, progress.focus, progress.sessions).concepts,
    [progress.drills, progress.focus, progress.sessions],
  )
  return (
    <Panel id="weak-title" title="Weak spots" className={className}>
      {weak.length ? (
        // The rows share the tile's height, up to 72px each, so three leave no gap under them
        <ul className="-mx-2 -mb-1.5 flex flex-1 flex-col">
          {weak.slice(0, WEAK_SHOWN).map((w) => (
            <WeakRow key={w.concept.id} weak={w} />
          ))}
        </ul>
      ) : (
        <p className="text-[14px] text-card-body">None right now.</p>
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
    <li className="flex max-h-[72px] flex-1 border-t border-card-border first:border-t-0">
      <button
        type="button"
        onClick={() => navigateFromHome(to)}
        // The topic, and what was missed, are in the name. Shaky in a study session alone can
        // make it weak, with no question missed
        aria-label={`${action}: ${w.concept.title}, ${CHAPTER_SHORT[w.concept.topic]}${n > 0 ? `, ${n} missed` : ''}${w.shaky ? ', Shaky in study' : ''}`}
        className={cn(HOME_ROW, 'min-h-11! py-0.5')}
      >
        <Target aria-hidden="true" className="size-5 shrink-0 text-mark-weak" strokeWidth={2} />
        <span className="min-w-0 flex-1 text-[15px] leading-5 font-semibold break-words text-ink-strong">
          {w.concept.title}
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
        className={HOME_ROW}
      >
        <span className="min-w-0 flex-1">
          <span className="block text-[15px] leading-5 font-semibold break-words text-ink-strong">
            {mockTitle(m)}
          </span>
          <span className="block text-[13px] leading-[18px] break-words text-card-body">
            {new Date(m.updatedAt).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })}
          </span>
        </span>
        {result && (
          <span
            className={cn(
              'flex shrink-0 items-center gap-1.5 text-[13px] font-medium',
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
