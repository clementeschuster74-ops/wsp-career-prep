import { ChevronLeft, Info } from 'lucide-react'
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Bar, Panel } from '@/components/report/Dashboard'
import { quietButton } from '@/components/shared/buttons'
import { badgeStatus, type BadgeKind } from '@/data/badges'
import { useProgress } from '@/data/progress'
import { exit } from '@/lib/motion'
import { useRole } from '@/lib/role'
import { navigate } from '@/lib/router'
import { ACHIEVEMENTS_PATH, PAGE_PATH } from '@/lib/routes'
import { cn } from '@/lib/utils'
import { BadgeEmblem } from './BadgeEmblem'

// Achievements (data/badges): milestones from what the app already saves, never part of readiness.
// On Home, a card with how many are earned, the latest three as emblems and the one you're nearest
// (by name; how it's earned is for screen readers here and the (i) on the list), with View all; the
// whole list at /home/achievements, by kind, as framed tiles: each earned one with its date, the
// rest greyed with where they stand, and an (i) that says how it's earned.

const useBadges = () => {
  const progress = useProgress()
  const role = useRole()
  return useMemo(() => badgeStatus(progress, role), [progress, role])
}
const date = (t: number) =>
  new Date(t).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })

export function AchievementsCard({ className }: { className?: string }) {
  const badges = useBadges()
  const earned = badges.filter((b) => b.earned)
  const latest = [...earned].sort((a, b) => (b.at ?? 0) - (a.at ?? 0)).slice(0, 4)
  // Before any is earned, the first ones to earn, greyed
  const firsts = badges.filter((b) => b.kind === 'first' && !b.earned)
  const shown = latest.length ? latest : firsts.slice(0, 4)
  // The count badge you're nearest to, once you've started on one; else the next first to earn
  const next = badges
    .flatMap((b) => (!b.earned && b.have && b.need ? [{ ...b, part: b.have / b.need }] : []))
    .sort((a, b) => b.part - a.part)[0]
  const first = !next ? firsts[0] : undefined
  return (
    <Panel
      id="achievements-title"
      title="Achievements"
      className={className}
      action={
        <button
          type="button"
          onClick={() => navigate(ACHIEVEMENTS_PATH)}
          className="text-[13.5px] font-medium text-brand hover:underline"
        >
          View all
        </button>
      }
    >
      <p className="text-[16px] text-card-body tabular-nums">
        <span className="stat-number text-[30px] leading-9 text-ink-strong">{earned.length}</span>
        {` of ${badges.length}`}
      </p>
      {/* The emblems take the height to spare, centered in it; the next to earn ringed in cyan */}
      {shown.length > 0 && (
        <ul
          aria-label={latest.length ? 'Latest earned' : 'First to earn'}
          className="grid flex-1 grid-cols-4 place-items-center gap-2 py-3"
        >
          {shown.map((b) => (
            // The emblem alone; its name is its label and tooltip
            <li key={b.id} title={b.name} aria-label={b.name} className="flex justify-center">
              <BadgeEmblem
                id={b.id}
                kind={b.kind}
                earned={b.earned}
                next={b.id === (first ?? next)?.id}
                size={52}
              />
            </li>
          ))}
        </ul>
      )}
      {first && (
        <p className="mt-3 flex items-center gap-2.5 border-t border-card-border pt-3 text-[13.5px] text-ink">
          <BadgeEmblem id={first.id} kind={first.kind} earned={false} size={22} />
          <span className="sr-only">Next: </span>
          <span className="min-w-0 break-words">
            {first.name}
            <span className="sr-only">: {first.detail}</span>
          </span>
        </p>
      )}
      {next && (
        <div className="mt-3 border-t border-card-border pt-3">
          {/* The badge you're nearest, greyed, with how far along it is */}
          <div className="flex items-center gap-2.5 text-[13.5px]">
            <BadgeEmblem id={next.id} kind={next.kind} earned={false} size={22} />
            <span className="min-w-0 flex-1">
              <span className="flex items-baseline justify-between gap-2">
                <span className="min-w-0 break-words text-ink">
                  <span className="sr-only">Next: </span>
                  {next.name}
                </span>
                <span className="shrink-0 text-muted tabular-nums">
                  {next.have}/{next.need}
                </span>
              </span>
              <Bar value={next.part} className="mt-1.5 h-1.5" />
            </span>
          </div>
        </div>
      )}
    </Panel>
  )
}

const KINDS: { kind: BadgeKind; title: string }[] = [
  { kind: 'first', title: 'Firsts' },
  { kind: 'level', title: 'Readiness' },
  { kind: 'category', title: 'Categories' },
  { kind: 'nailed', title: 'Nailed It' },
  { kind: 'learning', title: 'Learning' },
  { kind: 'streak', title: 'Streaks' },
  { kind: 'mock', title: 'Mock interviews' },
  { kind: 'game', title: 'Brain Teasers' },
]

export function AllAchievements() {
  const badges = useBadges()
  const earned = badges.filter((b) => b.earned).length
  const title = useRef<HTMLHeadingElement>(null)
  // Focus starts on the title when the page opens on its own; from the sidebar it stays there.
  useEffect(() => {
    if (document.activeElement === document.body) title.current?.focus({ preventScroll: true })
  }, [])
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
        Achievements
      </h1>
      <p className="mt-1 text-[14px] text-card-body tabular-nums">
        {earned} of {badges.length} earned
      </p>
      {KINDS.map(({ kind, title }) => {
        const list = badges.filter((b) => b.kind === kind)
        if (!list.length) return null
        return (
          <section key={kind} aria-labelledby={`kind-${kind}`} className="mt-8">
            <h2 id={`kind-${kind}`} className="text-[14px] font-semibold text-ink-strong">
              {title}
            </h2>
            <ul className="mt-3 grid grid-cols-2 gap-3 sm:grid-cols-3 md:grid-cols-4">
              {list.map((b) => (
                <li key={b.id} className="flex">
                  <Tile b={b} />
                </li>
              ))}
            </ul>
          </section>
        )
      })}
    </div>
  )
}

// A badge as a framed tile: the emblem, its name, and when it was earned or where it stands (Not
// yet for one without a count), with an (i) in the corner that says how it's earned.
function Tile({ b }: { b: ReturnType<typeof badgeStatus>[number] }) {
  const status = b.earned
    ? b.at
      ? `Earned ${date(b.at)}`
      : 'Earned'
    : b.need
      ? `${Math.min(b.have ?? 0, b.need)} of ${b.need}`
      : 'Not yet'
  return (
    <div className="relative flex w-full flex-col items-center rounded-xl border border-card-border bg-surface px-3 pt-6 pb-4 text-center">
      <BadgeInfo name={b.name} detail={b.detail} />
      <BadgeEmblem id={b.id} kind={b.kind} earned={b.earned} />
      <span
        className={cn(
          'mt-3 text-[13.5px] leading-snug font-semibold break-words',
          b.earned ? 'text-ink-strong' : 'text-muted',
        )}
      >
        {b.name}
      </span>
      {/* A locked badge's grey emblem already says "not yet"; only dates and counts are shown. */}
      <span
        className={cn(
          'mt-1 text-[13px] leading-snug text-muted tabular-nums',
          status === 'Not yet' && 'sr-only',
        )}
      >
        {status}
      </span>
    </div>
  )
}

// How a badge is earned, in a small popover from the tile's corner: opens on click or tap, closes on
// a second press, Escape, a press outside or tabbing away (as Home's HowItWorks).
function BadgeInfo({ name, detail }: { name: string; detail: string }) {
  const [open, setOpen] = useState(false)
  const id = useId()
  const rootRef = useRef<HTMLDivElement>(null)
  const panelRef = useRef<HTMLParagraphElement>(null)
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
      // As wide as the tile, so the popover stays inside it in either column
      className="pointer-events-none absolute inset-x-1.5 top-1.5 flex justify-end"
      onBlur={(e) => {
        if (e.relatedTarget && !e.currentTarget.contains(e.relatedTarget)) close()
      }}
    >
      <button
        type="button"
        aria-label={`How to earn ${name}`}
        aria-expanded={open}
        aria-controls={id}
        onClick={() => (open ? close() : setOpen(true))}
        className="touch-target pointer-events-auto flex size-8 items-center justify-center rounded-md text-icon-muted transition-colors hover:bg-row hover:text-ink-strong"
      >
        <Info className="size-4" strokeWidth={2} />
      </button>
      {open && (
        <p
          ref={panelRef}
          id={id}
          role="status"
          className="wsp-popover pointer-events-auto absolute inset-x-0 top-full z-30 mt-1 rounded-lg border border-card-border bg-surface p-3 text-left text-[12.5px] leading-snug text-card-body shadow-lg"
        >
          {detail}
        </p>
      )}
    </div>
  )
}
