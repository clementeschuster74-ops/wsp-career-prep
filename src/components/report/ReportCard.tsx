import { ArrowRight, Check, Info } from 'lucide-react'
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { CURRICULA, type Role } from '@/data/curriculum'
import { conceptsUnderstood } from '@/data/focus'
import { ALL, topicAction } from '@/data/nextStep'
import { useProgress } from '@/data/progress'
import { questionsUrl } from '@/lib/routes'
import { Bar, Panel } from './Dashboard'
import { secondaryButton } from '@/components/shared/buttons'
import { LEVELS, type TopicGrade } from '@/data/readiness'
import { bandLabel } from '@/data/questionMeta'
import { Tooltip } from '@/components/questions/MetaIcons'
import { navigate } from '@/lib/router'
import { exit } from '@/lib/motion'
import { cn } from '@/lib/utils'

// Home's level and By topic parts (see components/home/Home): the four levels, how the level is
// worked out, and each topic on the list with its next step toward the goal.

// Each technical topic on the role's list, its level and its one next step.
export function ByTopic({ topics, className }: { topics: TopicGrade[]; className?: string }) {
  return (
    <Panel id="topics-title" title="By topic" className={cn('@container', className)}>
      <div
        aria-hidden="true"
        className={cn('report-topic-head pb-2 text-[11.5px] text-muted', TOPIC_COLUMNS)}
      >
        <span>Topic</span>
        <span>Level</span>
        <span>Avg</span>
        <span>To goal</span>
        <span className="text-right">Next step</span>
      </div>
      <ul className="-mb-2 divide-y divide-card-border">
        {topics.map((t) => (
          <TopicRow key={t.topic} grade={t} />
        ))}
      </ul>
    </Panel>
  )
}

// By topic's table columns, shared by its header and rows. A long topic name wraps rather than
// being cut off.
const TOPIC_COLUMNS = 'grid grid-cols-[minmax(9rem,1fr)_132px_92px_minmax(104px,0.5fr)_10rem] gap-4'

// A topic on the list, opening its always- and often-asked questions in All questions. The level,
// with how many of them you've practiced and how many of its concepts you understand, your average
// on them, then one thing to do: whichever of practicing more or scoring higher is holding the
// topic back, opening just those questions.
function TopicRow({ grade: t }: { grade: TopicGrade }) {
  const progress = useProgress()
  const action = topicAction(t)
  const avg = t.strength
  const started = t.practiced > 0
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
          onClick={() =>
            navigate(questionsUrl({ ...ALL, tiers: ['always', 'usually'], topic: t.topic }))
          }
          className="min-w-0 text-left text-[14px] font-medium break-words text-ink-strong after:absolute after:inset-0"
        >
          {t.topic}
        </button>
        {/* The milestone reached, with how many of the topic's questions are practiced under it */}
        <span className="min-w-0 text-[13px] font-medium text-ink-strong">
          {t.practiced ? t.level : <span className="font-normal text-muted">Not tested</span>}
          <span className="mt-0.5 block text-[11.5px] font-normal text-muted tabular-nums">
            {t.practiced} of {t.total} practiced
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
        <span data-empty={avg === null ? '' : undefined} className="text-[13px] text-ink">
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
            bandLabel(avg)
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
export function HowItWorks({ role }: { role: Role }) {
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
            <span className="font-medium text-ink-strong">always- and often-asked questions</span>{' '}
            for {role}, the same list Questions opens on.
          </p>
          <p>
            <span className="font-medium text-ink-strong">Coverage</span> is how many of them you’ve
            practiced. <span className="font-medium text-ink-strong">Strength</span> is how your
            latest drills on those went, on average.
          </p>
          <p>The levels:</p>
          <ul className="space-y-1">
            <li>Analyst: a quarter covered, at the top of Shaky on average</li>
            <li>Associate: 60% covered, Almost There on average</li>
            <li>
              Managing Director: every always-asked question practiced with none Shaky, 90% of the
              often-asked ones, and close to Nailed It on average
            </li>
          </ul>
          <p>
            Managing Director is the goal; the others are milestones on the way. Each topic’s next
            step gets you closer to it: practice its questions, then raise your average.
          </p>
          <p>Each topic gets its level the same way, from its own questions.</p>
        </div>
      )}
    </div>
  )
}

// The four levels in a row, the current one marked and filled as far as they've come toward the
// next.
export function Ladder({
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
              className="meter-fill block h-full rounded-full bg-progress"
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
