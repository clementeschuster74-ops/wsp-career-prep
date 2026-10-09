import { ArrowRight, BookOpen, CalendarDays, MessageSquareText, UsersRound } from 'lucide-react'
import { useRef, useState } from 'react'
import { flushSync } from 'react-dom'
import { dayKey, practiceThisWeek } from '@/data/activity'
import {
  lastScore,
  mockTitle,
  mocksByDate,
  type MockInterview,
  type Progress,
} from '@/data/progress'
import { questionById } from '@/data/questions'
import { findLesson } from '@/data/sessions'
import { replan } from '@/data/plan'
import { daysUntil, setGoals, useGoals, WEEKLY_GOALS, type Goals } from '@/lib/goals'
import { useRole } from '@/lib/role'
import { navigate } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { useHeightShift } from '@/lib/motion'
import { cn } from '@/lib/utils'
import { PlanLine } from './StudyPlan'

// The Progress dashboard's smaller panels: this week against the student's goal, their mock
// interviews, and what they did most recently. Each is a heading over one card, like every
// section on the page.

export function Panel({
  id,
  title,
  action,
  className,
  children,
}: {
  id: string
  title: string
  action?: React.ReactNode
  className?: string
  children: React.ReactNode
}) {
  return (
    <section aria-labelledby={id} className={cn('flex min-w-0 flex-col', className)}>
      <div className="flex min-h-8 items-center justify-between gap-3">
        <h2 id={id} className="text-[15px] font-semibold text-ink-strong">
          {title}
        </h2>
        {action}
      </div>
      <div className="mt-3 flex-1 rounded-xl border border-card-border bg-surface px-5 py-4">
        {children}
      </div>
    </section>
  )
}

// A thin meter: the number beside it says how it's going, the fill just how full.
export function Bar({ value, className }: { value: number; className?: string }) {
  return (
    <span className={cn('block overflow-hidden rounded-full bg-ink/10', className)}>
      <span
        className="meter-fill block h-full rounded-full bg-meter"
        style={{ width: `${Math.round(Math.min(1, Math.max(0, value)) * 100)}%` }}
      />
    </span>
  )
}

const quietButton =
  'flex min-h-8 items-center gap-1 rounded-md px-2 text-[12.5px] text-card-body transition-colors hover:bg-row hover:text-ink-strong'
// The page's outlined buttons (44px tall on phones, from the workspace's touch-target rule).
export const secondaryButton =
  'flex min-h-9 items-center gap-1 rounded-lg border border-card-border-hover bg-surface px-3 text-[12.5px] whitespace-nowrap text-ink transition-colors hover:bg-row'

export function ThisWeek({ progress }: { progress: Progress }) {
  const goals = useGoals()
  const role = useRole()
  const [editing, setEditing] = useState(false)
  const editButton = useRef<HTMLButtonElement>(null)
  // The card eases to the form's height and back, so the page below doesn't jump.
  const body = useHeightShift<HTMLDivElement>(editing)
  // Closing the form puts focus back on Edit goals, which it replaced.
  const close = () => {
    flushSync(() => setEditing(false))
    editButton.current?.focus()
  }
  // A new date or weekly goal rebuilds the plan from the same test.
  const save = (next: Goals) => {
    const changed =
      next.interviewDate !== goals.interviewDate || next.weeklyGoal !== goals.weeklyGoal
    setGoals(next)
    if (changed) replan(role, next, progress)
    close()
  }
  const done = practiceThisWeek(progress)
  const left = goals.weeklyGoal - done
  return (
    <Panel
      id="week-title"
      title="This week"
      action={
        !editing && (
          <button
            ref={editButton}
            type="button"
            onClick={() => setEditing(true)}
            className={quietButton}
          >
            Edit goals
          </button>
        )
      }
    >
      <div ref={body}>
        {editing ? (
          <GoalsForm onSave={save} onCancel={close} />
        ) : (
          <>
            <p className="text-[13px] text-card-body">
              <span className="text-[20px] leading-7 font-semibold text-ink-strong">{done}</span>
              {` of ${goals.weeklyGoal} questions and concepts`}
            </p>
            <Bar value={done / goals.weeklyGoal} className="mt-2 h-1.5" />
            <p className="mt-2 text-[12px] text-card-body">
              {left > 0 ? `${left} to go by Saturday.` : 'Weekly goal reached.'}
            </p>
            <div className="mt-4 space-y-2.5 border-t border-card-border pt-3 text-[13px] text-ink">
              <div className="flex items-center gap-2">
                <CalendarDays className="size-4 shrink-0 text-icon-muted" strokeWidth={2} />
                {goals.interviewDate ? (
                  <span>{countdown(goals.interviewDate)}</span>
                ) : (
                  <button
                    type="button"
                    onClick={() => setEditing(true)}
                    className="text-left underline decoration-card-border-hover underline-offset-4 transition-colors hover:decoration-ink"
                  >
                    Add your interview date
                  </button>
                )}
              </div>
              <PlanLine />
            </div>
          </>
        )}
      </div>
    </Panel>
  )
}

function countdown(date: string) {
  const days = daysUntil(date)
  const [y, m, d] = date.split('-').map(Number)
  const when = new Date(y, m - 1, d).toLocaleDateString('en-US', {
    weekday: 'short',
    month: 'short',
    day: 'numeric',
  })
  if (days > 1) return `Interview in ${days} days · ${when}`
  if (days === 1) return `Interview tomorrow · ${when}`
  if (days === 0) return 'Interview today. Good luck.'
  return `Your interview on ${when} has passed. Update the date.`
}

// The date and the weekly goal side by side where they fit (each at a sensible width, so the
// date picker and the goal's menu stay small), with Cancel and Save on the right.
function GoalsForm({ onSave, onCancel }: { onSave: (goals: Goals) => void; onCancel: () => void }) {
  const goals = useGoals()
  const [date, setDate] = useState(goals.interviewDate ?? '')
  const [weekly, setWeekly] = useState(goals.weeklyGoal)
  const field =
    'mt-1 block h-9 w-full min-w-0 rounded-md border border-field-border bg-surface px-2.5 text-[13px] text-ink'
  return (
    <form
      onSubmit={(e) => {
        e.preventDefault()
        onSave({ interviewDate: date || null, weeklyGoal: weekly })
      }}
      onKeyDown={(e) => {
        if (e.key !== 'Escape') return
        e.preventDefault()
        onCancel()
      }}
      className="flex flex-wrap items-end gap-3"
    >
      <label className="max-w-[200px] min-w-0 flex-[1_1_150px] text-[12px] text-card-body">
        Interview date
        <input
          // Opening the form starts on its first field
          autoFocus
          type="date"
          value={date}
          onChange={(e) => setDate(e.target.value)}
          className={field}
        />
      </label>
      <label className="max-w-[170px] min-w-0 flex-[1_1_120px] text-[12px] text-card-body">
        Weekly goal
        <select
          value={weekly}
          onChange={(e) => setWeekly(Number(e.target.value))}
          className={field}
        >
          {WEEKLY_GOALS.map((n) => (
            <option key={n} value={n}>
              {n} a week
            </option>
          ))}
        </select>
      </label>
      <div className="ml-auto flex gap-2">
        <button type="button" onClick={onCancel} className={cn(quietButton, 'min-h-9 px-3')}>
          Cancel
        </button>
        <button
          type="submit"
          className="flex min-h-9 items-center rounded-lg bg-ink-strong px-3.5 text-[12.5px] font-medium text-on-ink transition-colors hover:bg-ink"
        >
          Save
        </button>
      </div>
    </form>
  )
}

const mockScore = (m: MockInterview) => {
  const scores = m.rounds.flatMap((r) => r.answers.map((a) => a.score))
  return scores.length ? scores.reduce((a, b) => a + b, 0) / scores.length : null
}

export function MockSummary({ progress }: { progress: Progress }) {
  const mocks = mocksByDate(progress)
  const ongoing = mocks.find((m) => !m.done)
  const latest = mocks.find((m) => m.done)
  const completed = mocks.filter((m) => m.done).length
  const score = latest ? mockScore(latest) : null
  return (
    <Panel
      id="mocks-title"
      title="Mock interviews"
      action={
        completed > 0 && (
          <span className="text-[12px] text-card-body tabular-nums">{completed} completed</span>
        )
      }
    >
      <div className="flex h-full flex-col">
        {latest ? (
          <button
            type="button"
            onClick={() => navigate(`${PAGE_PATH['mock-interviews']}/${latest.id}`)}
            className="-mx-2 rounded-lg px-2 py-1 text-left transition-colors hover:bg-row"
          >
            <span className="block text-[12px] text-card-body">
              Latest · {relative(latest.updatedAt)}
            </span>
            <span className="mt-0.5 block text-[13.5px] font-medium text-ink-strong">
              {mockTitle(latest)}
            </span>
            <span className="mt-1 block text-[13px] text-card-body">
              <span className="text-[20px] leading-7 font-semibold text-ink-strong">
                {score === null ? '—' : score.toFixed(1)}
              </span>
              /10 average
            </span>
          </button>
        ) : (
          <p className="text-[13px] text-card-body">
            A realistic interview for your role, with feedback at the end.
          </p>
        )}
        <div className="mt-auto pt-4">
          <button
            type="button"
            onClick={() =>
              navigate(`${PAGE_PATH['mock-interviews']}/${ongoing ? ongoing.id : 'new'}`)
            }
            className={cn(
              secondaryButton,
              'w-full justify-center gap-2 font-medium text-ink-strong',
            )}
          >
            {ongoing ? 'Resume your mock interview' : 'Start a mock interview'}
            <ArrowRight className="size-4" strokeWidth={2} />
          </button>
        </div>
      </div>
    </Panel>
  )
}

type Item = {
  at: number
  kind: 'Drill' | 'Study' | 'Mock'
  title: string
  detail: string
  to: string
}
const ICONS = { Drill: MessageSquareText, Study: BookOpen, Mock: UsersRound }

// The latest things the student did, newest first, each opening where they left it.
function recentItems(progress: Progress, n = 6): Item[] {
  const items: Item[] = []
  for (const [id, record] of Object.entries(progress.drills)) {
    const x = questionById(id)
    if (!x) continue
    const score = lastScore(record)
    items.push({
      at: record.at,
      kind: 'Drill',
      title: `${x.number} · ${x.q}`,
      detail: score === undefined ? 'Answered' : `Scored ${score}/10`,
      to: `${PAGE_PATH['question-bank']}/${x.number}`,
    })
  }
  for (const c of Object.values(progress.conversations)) {
    const found = findLesson(c.lessonId)
    if (!found) continue
    items.push({
      at: c.updatedAt,
      kind: 'Study',
      title: found.lesson.title,
      detail: 'Study session',
      to: `${PAGE_PATH.coaching}/${found.lesson.id}?c=${encodeURIComponent(c.id)}`,
    })
  }
  for (const m of Object.values(progress.mocks)) {
    const score = mockScore(m)
    items.push({
      at: m.updatedAt,
      kind: 'Mock',
      title: mockTitle(m),
      detail: !m.done
        ? 'Mock interview in progress'
        : score === null
          ? 'Mock interview'
          : `Mock interview · averaged ${score.toFixed(1)}/10`,
      to: `${PAGE_PATH['mock-interviews']}/${m.id}`,
    })
  }
  return items.sort((a, b) => b.at - a.at).slice(0, n)
}

export function RecentActivity({ progress }: { progress: Progress }) {
  const items = recentItems(progress)
  return (
    <Panel id="recent-title" title="Recent activity">
      {items.length ? (
        <ul className="-my-1 divide-y divide-card-border">
          {items.map((item) => {
            const Icon = ICONS[item.kind]
            return (
              <li key={`${item.kind}-${item.to}`}>
                <button
                  type="button"
                  onClick={() => navigate(item.to)}
                  className="-mx-2 flex w-[calc(100%+16px)] items-center gap-3 rounded-lg px-2 py-2.5 text-left transition-colors hover:bg-row"
                >
                  <Icon className="size-4 shrink-0 text-icon-muted" strokeWidth={2} />
                  <span className="min-w-0 flex-1">
                    <span className="block truncate text-[13.5px] text-ink-strong">
                      {item.title}
                    </span>
                    <span className="block text-[12px] text-card-body">
                      {item.detail} · {relative(item.at)}
                    </span>
                  </span>
                  <ArrowRight className="size-3.5 shrink-0 text-icon-muted" strokeWidth={2} />
                </button>
              </li>
            )
          })}
        </ul>
      ) : (
        <p className="text-[13px] text-card-body">
          Drills, study sessions and mock interviews you do show up here, newest first.
        </p>
      )}
    </Panel>
  )
}

function relative(t: number) {
  const days = -daysUntil(dayKey(t))
  if (days <= 0) return 'Today'
  if (days === 1) return 'Yesterday'
  if (days < 7) return `${days} days ago`
  return new Date(t).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })
}
