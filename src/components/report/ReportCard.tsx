import { ArrowRight, Check, GraduationCap, Info } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'
import type { Role } from '@/data/curriculum'
import { lastScore, useProgress, type DrillRecord } from '@/data/progress'
import type { Question } from '@/data/questions'
import { LEVELS, reportCard, type Measure, type TopicGrade } from '@/data/readiness'
import { useRole } from '@/lib/role'
import { RolePicker } from '@/components/shared/RolePicker'
import { navigate } from '@/lib/router'
import { TIER_LABEL } from '@/data/questionMeta'
import { questionsUrl, type QuestionView } from '@/lib/routes'
import { cn } from '@/lib/utils'

// The Report Card: how ready the student is for the role they're preparing for, from how they've
// drilled (see data/readiness). Low scores themselves are found with the Question Bank's Score
// filter; this page stays high level.

const ALL: QuestionView = {
  topic: null,
  q: '',
  yours: false,
  tiers: [],
  difficulties: [],
  scores: [],
  starred: false,
  concept: null,
  page: 1,
}

export function ReportCard() {
  const progress = useProgress()
  const role = useRole()
  const card = reportCard(role, progress.drills)

  return (
    <div className="report-card mx-auto max-w-[1024px] pt-[47px] pb-16">
      <div className="flex flex-wrap items-start justify-between gap-4">
        <h1 className="flex items-center gap-3 text-[26px] leading-8 font-semibold text-ink-strong">
          <GraduationCap className="size-[26px] shrink-0" strokeWidth={1.75} />
          Report Card
        </h1>
        <RolePicker />
      </div>

      {/* Overall readiness, always with what it's based on */}
      <section aria-label="Readiness" className="relative mt-8 rounded-xl bg-report p-6">
        <div className="absolute top-5 right-5">
          <HowItWorks role={role} />
        </div>
        <div className="grid items-center gap-8 md:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]">
          {/* The level and the line toward the next one */}
          <div className="min-w-0">
            <p className="text-[26px] leading-8 font-semibold text-ink-strong">
              {card.overall.level}
            </p>
            <Ladder
              index={card.overall.levelIndex}
              progress={card.overall.progress}
              className="mt-4"
            />
            {/* The goal is the top level; the others are milestones on the way */}
            <p className="mt-5 text-[13px] leading-normal text-card-body">
              <span className="font-medium text-ink-strong">
                Goal: {LEVELS[LEVELS.length - 1]}.
              </span>{' '}
              {goalText(card.overall)}
            </p>
          </div>
          {/* What the level rests on */}
          <div className="report-metrics flex justify-center gap-8 md:justify-end md:pr-6">
            <Ring
              label="Coverage"
              value={`${Math.round(card.overall.coverage * 100)}%`}
              share={card.overall.coverage}
              detail={`${card.overall.practiced} of ${card.overall.total} always-asked questions`}
            />
            <Ring
              label="Strength"
              value={card.overall.strength === null ? '—' : card.overall.strength.toFixed(1)}
              share={(card.overall.strength ?? 0) / 10}
              detail="Average score of questions drilled"
            />
          </div>
        </div>
      </section>

      <section aria-label="Topics" className="mt-10">
        <Title>By topic</Title>
        <p className="mt-1 text-[12.5px] text-card-body">
          Each topic on your list, and the next step toward{' '}
          {LEVELS[LEVELS.length - 1].toLowerCase()}.
        </p>
        <ul className="mt-3 divide-y divide-card-border border-y border-card-border">
          {card.topics.map((t) => (
            <TopicRow key={t.topic} grade={t} />
          ))}
        </ul>
      </section>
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
type Action = { label: string; to: string }
function topicAction(t: TopicGrade, drills: Record<string, DrillRecord>): Action | null {
  const g = t.toGoal
  if (t.done) return null
  const drill = (label: string, questions: Question[], patch: Partial<QuestionView>) => {
    const first = [...questions].sort((a, b) =>
      a.number.localeCompare(b.number, undefined, { numeric: true }),
    )[0]
    const view = { ...ALL, yours: true, topic: t.topic, ...patch }
    return { label, to: first ? questionsUrl(view, first.number, true) : questionsUrl(view) }
  }
  // 1. Practice the always-asked questions not done yet.
  if (g.more > 0)
    return drill(
      t.practiced ? `Practice ${g.more} more` : `Start: ${g.more} to practice`,
      t.untested,
      { tiers: ['must-know'], scores: ['none'] },
    )
  // 2. Raise the average, worst first.
  if (g.needsStrength) {
    if (t.low.length)
      return drill(`Redo ${t.low.length} under 5`, t.low, { tiers: ['must-know'], scores: ['0-4'] })
    if (t.mid.length)
      return drill(`Redo ${t.mid.length} scored 5–7`, t.mid, {
        tiers: ['must-know'],
        scores: ['5-7'],
      })
    // Everything's 8+ but the average is short: the lowest-scoring one first.
    const lowest = [...t.practicedQuestions].sort(
      (a, b) => (lastScore(drills[a.id]) ?? 0) - (lastScore(drills[b.id]) ?? 0),
    )
    return {
      label: `Raise to ${g.strength}+`,
      to: questionsUrl(
        { ...ALL, yours: true, topic: t.topic, tiers: ['must-know'] },
        lowest[0]?.number,
        true,
      ),
    }
  }
  // 3. Practice half the frequently-asked ones.
  if (g.extraMore > 0)
    return drill(`Practice ${g.extraMore} frequently asked`, t.essentialUntested, {
      tiers: ['essential'],
      scores: ['none'],
    })
  return null
}

function TopicRow({ grade: t }: { grade: TopicGrade }) {
  const action = topicAction(t, useProgress().drills)
  return (
    // The topic name is the row's link (stretched over it); the action sits above it.
    <li className="report-topic relative grid grid-cols-[minmax(0,1fr)_132px_64px_minmax(120px,170px)_170px] items-center gap-4 px-1 py-3 hover:bg-row">
      <button
        type="button"
        onClick={() => navigate(questionsUrl({ ...ALL, yours: true, topic: t.topic }))}
        className="min-w-0 truncate text-left text-[14px] font-medium text-ink-strong after:absolute after:inset-0"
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
        className="text-[13px] text-ink tabular-nums"
        title="Average score on this topic's always-asked questions"
      >
        {t.graded && t.strength !== null ? (
          t.strength.toFixed(1)
        ) : (
          <span className="text-muted">—</span>
        )}
      </span>
      <span className="min-w-0">
        <Bar value={t.goalProgress} className="h-1.5" />
        <span className="mt-1 block text-[11.5px] text-muted tabular-nums">
          {Math.round(t.goalProgress * 100)}% to goal
        </span>
      </span>
      <span className="relative z-10 justify-self-end">
        {action ? (
          <button
            type="button"
            onClick={() => navigate(action.to)}
            className="flex h-7 items-center gap-1 rounded-md border border-card-border-hover bg-surface px-2.5 text-[12px] whitespace-nowrap text-ink hover:bg-row"
          >
            {action.label}
            <ArrowRight className="size-3.5" strokeWidth={2} />
          </button>
        ) : (
          <span className="flex items-center gap-1 text-[12px] font-medium text-ink-strong">
            <Check className="size-3.5 text-level-easy" strokeWidth={2.5} />
            {t.graded ? LEVELS[LEVELS.length - 1] : 'Done'}
          </span>
        )}
      </span>
    </li>
  )
}

// Every meter fills in the same blue: the number says how it's going, the fill just how full.
function Bar({ value, className }: { value: number; className?: string }) {
  return (
    <span className={cn('block overflow-hidden rounded-full bg-ink/10', className)}>
      <span
        className="block h-full rounded-full bg-meter"
        style={{ width: `${Math.round(Math.min(1, Math.max(0, value)) * 100)}%` }}
      />
    </span>
  )
}

// How the level is worked out, folded into an info button at the top right of the module.
function HowItWorks({ role }: { role: Role }) {
  const [open, setOpen] = useState(false)
  const rootRef = useRef<HTMLDivElement>(null)
  useEffect(() => {
    if (!open) return
    const onPointerDown = (e: PointerEvent) => {
      if (!rootRef.current?.contains(e.target as Node)) setOpen(false)
    }
    const onKeyDown = (e: KeyboardEvent) => e.key === 'Escape' && setOpen(false)
    document.addEventListener('pointerdown', onPointerDown)
    document.addEventListener('keydown', onKeyDown)
    return () => {
      document.removeEventListener('pointerdown', onPointerDown)
      document.removeEventListener('keydown', onKeyDown)
    }
  }, [open])
  return (
    <div ref={rootRef} className="relative -mt-1 -mr-1">
      <button
        type="button"
        aria-label="How your level is worked out"
        aria-expanded={open}
        onClick={() => setOpen((o) => !o)}
        className="flex size-7 items-center justify-center rounded-md text-icon-muted hover:bg-row hover:text-ink-strong"
      >
        <Info className="size-4" strokeWidth={2} />
      </button>
      {open && (
        <div
          role="dialog"
          aria-label="How your level is worked out"
          className="report-explanation absolute top-full right-0 z-30 mt-1.5 w-[340px] space-y-2.5 rounded-xl border border-card-border bg-surface p-4 text-[12.5px] leading-normal text-card-body shadow-lg"
        >
          <p>
            <span className="font-medium text-ink-strong">Always-asked questions</span> are the ones
            on your {role} list you’ll almost certainly be asked, the same list the Question Bank
            opens on.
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
            <span
              className="block h-full rounded-full bg-meter"
              style={{
                width: `${i < index ? 100 : i === index ? Math.max(4, Math.round(progress * 100)) : 0}%`,
              }}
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

// A ring meter with its number in the middle.
function Ring({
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
  const r = 34
  const around = 2 * Math.PI * r
  const filled = Math.min(1, Math.max(0, share)) * around
  return (
    <figure className="flex w-[104px] flex-col items-center text-center">
      <div className="relative size-[88px]">
        <svg viewBox="0 0 80 80" className="size-full -rotate-90" aria-hidden="true">
          <circle cx="40" cy="40" r={r} fill="none" strokeWidth="7" className="stroke-ink/10" />
          <circle
            cx="40"
            cy="40"
            r={r}
            fill="none"
            strokeWidth="7"
            strokeLinecap="round"
            stroke="currentColor"
            strokeDasharray={`${filled} ${around}`}
            className={cn('text-meter', share <= 0 && 'opacity-0')}
          />
        </svg>
        <span className="absolute inset-0 flex items-center justify-center text-[19px] font-semibold text-ink-strong tabular-nums">
          {value}
        </span>
      </div>
      <figcaption className="mt-2">
        <span className="block text-[12.5px] font-medium text-ink">{label}</span>
        <span className="block text-[11.5px] leading-snug text-muted">{detail}</span>
      </figcaption>
    </figure>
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

const Title = ({ children }: { children: React.ReactNode }) => (
  <h2 className="text-[15px] font-semibold text-ink-strong">{children}</h2>
)
