import { Check, ChevronLeft } from 'lucide-react'
import { useEffect, useMemo, useRef } from 'react'
import { Bar, Panel } from '@/components/report/Dashboard'
import { quietButton } from '@/components/shared/buttons'
import { badgeStatus, type BadgeKind } from '@/data/badges'
import { useProgress } from '@/data/progress'
import { useRole } from '@/lib/role'
import { navigate } from '@/lib/router'
import { ACHIEVEMENTS_PATH, PAGE_PATH } from '@/lib/routes'
import { cn } from '@/lib/utils'

// Achievements (data/badges): milestones from what the app already saves, never part of readiness.
// On Home, a card with how many are earned, the latest three and the one you're nearest, with View all; the whole list at
// /home/achievements, by kind, each earned one with its date and the rest with where they stand.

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
  const latest = [...earned].sort((a, b) => (b.at ?? 0) - (a.at ?? 0)).slice(0, 3)
  // The count badge you're nearest to, once you've started on one
  const next = badges
    .flatMap((b) => (!b.earned && b.have && b.need ? [{ ...b, part: b.have / b.need }] : []))
    .sort((a, b) => b.part - a.part)[0]
  return (
    <Panel
      id="achievements-title"
      title="Achievements"
      className={className}
      action={
        <button
          type="button"
          onClick={() => navigate(ACHIEVEMENTS_PATH)}
          className="text-[12.5px] font-medium text-brand hover:underline"
        >
          View all
        </button>
      }
    >
      <p className="text-[13px] text-card-body tabular-nums">
        <span className="text-[20px] leading-7 font-semibold text-ink-strong">{earned.length}</span>
        {` of ${badges.length} earned`}
      </p>
      {latest.length > 0 && (
        <ul className="mt-2 space-y-1.5">
          {latest.map((b) => (
            <li key={b.id} className="flex items-center gap-2 text-[13px] text-ink">
              <Earned />
              <span className="min-w-0 flex-1 truncate">{b.name}</span>
            </li>
          ))}
        </ul>
      )}
      {next && (
        <div className="mt-3 border-t border-card-border pt-3">
          <p className="flex items-baseline justify-between gap-2 text-[12.5px]">
            <span className="min-w-0 truncate text-ink" title={next.detail}>
              <span className="text-muted">Next: </span>
              {next.name}
            </span>
            <span className="shrink-0 text-muted tabular-nums">
              {next.have} of {next.need}
            </span>
          </p>
          <Bar value={next.part} className="mt-1.5 h-1.5" />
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
            <ul className="mt-2 rounded-xl border border-card-border bg-surface px-3 py-1.5">
              {list.map((b) => (
                <li key={b.id} className="flex items-center gap-3 rounded-lg px-2 py-2.5">
                  {b.earned ? <Earned /> : <Pending />}
                  <span className="min-w-0 flex-1">
                    <span
                      className={cn(
                        'block text-[14px] font-medium',
                        b.earned ? 'text-ink-strong' : 'text-card-body',
                      )}
                    >
                      {b.name}
                    </span>
                    <span className="block text-[12.5px] text-muted">{b.detail}</span>
                  </span>
                  <span className="shrink-0 text-[12px] text-muted tabular-nums">
                    {b.earned
                      ? b.at
                        ? date(b.at)
                        : 'Earned'
                      : b.need
                        ? `${Math.min(b.have ?? 0, b.need)} of ${b.need}`
                        : ''}
                  </span>
                </li>
              ))}
            </ul>
          </section>
        )
      })}
    </div>
  )
}

const Earned = () => (
  <span
    role="img"
    aria-label="Earned"
    className="flex size-5 shrink-0 items-center justify-center rounded-full bg-progress text-on-ink"
  >
    <Check aria-hidden="true" className="size-3" strokeWidth={3} />
  </span>
)
const Pending = () => (
  <span
    role="img"
    aria-label="Not yet"
    className="size-5 shrink-0 rounded-full border-2 border-icon-faint"
  />
)
