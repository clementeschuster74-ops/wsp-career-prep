import { Check, ListChecks, X } from 'lucide-react'
import { useState } from 'react'
import { testItems } from '@/data/placement'
import {
  formatDay,
  planApplies,
  planWeek,
  replan,
  usePlanBuilding,
  weekItems,
  type PlanItem,
} from '@/data/plan'
import { useProgress, type StudyPlan } from '@/data/progress'
import { questionByNumber } from '@/data/questions'
import { findLesson } from '@/data/sessions'
import { Modal } from '@/components/shared/Modal'
import { daysUntil, useGoals } from '@/lib/goals'
import { useRole } from '@/lib/role'
import { navigate, useLocation } from '@/lib/router'
import { PAGE_PATH, PLAN_PATH, TEST_PATH } from '@/lib/routes'
import { cn } from '@/lib/utils'

// The study plan on Progress, under the interview date in This week: the way in to the placement
// test, then the plan's current week, with the whole plan in a dialog (at /progress?plan).

const link =
  'text-left text-ink underline decoration-card-border-hover underline-offset-4 transition-colors hover:decoration-ink'

export function PlanLine() {
  const progress = useProgress()
  const role = useRole()
  const goals = useGoals()
  const building = usePlanBuilding()
  const { params } = useLocation()
  if (!goals.interviewDate || daysUntil(goals.interviewDate) < 0) return null
  const test = progress.placement?.role === role ? progress.placement : undefined
  const plan = planApplies(progress.plan, role, goals.interviewDate) ? progress.plan! : null
  let line: React.ReactNode
  if (building) line = <span role="status">Building your plan…</span>
  else if (plan) {
    const w = planWeek(plan)
    line = (
      <>
        <span className="min-w-0 flex-1">
          Week {w + 1} of {plan.weeks.length} · {plan.weeks[w].focus}
        </span>
        <button
          type="button"
          onClick={() => navigate(PLAN_PATH)}
          className={cn(link, 'shrink-0 text-[12.5px]')}
        >
          View plan
        </button>
      </>
    )
  } else if (test && !test.finishedAt) {
    const items = testItems(test, progress.drills)
    line = (
      <button type="button" onClick={() => navigate(TEST_PATH)} className={link}>
        Finish the placement test ({items.filter((i) => i.result).length} of{' '}
        {items.filter((i) => !i.dropped).length})
      </button>
    )
  } else if (test)
    line = (
      <button type="button" onClick={() => replan(role, goals, progress)} className={link}>
        Plan the days to your interview
      </button>
    )
  else
    line = (
      <button type="button" onClick={() => navigate(TEST_PATH)} className={link}>
        Plan it: take the placement test
      </button>
    )
  return (
    <>
      {/* Keyed, so building the plan and the plan itself crossfade in. */}
      <div key={`${building} ${!!plan}`} className="enter-fade flex items-center gap-2">
        <ListChecks className="size-4 shrink-0 text-icon-muted" strokeWidth={2} />
        {line}
      </div>
      {plan && params.has('plan') && (
        <PlanDialog
          plan={plan}
          onClose={() => navigate(PAGE_PATH['report-card'], { replace: true })}
        />
      )}
    </>
  )
}

const VISIBLE = 6

function PlanDialog({ plan, onClose }: { plan: StudyPlan; onClose: () => void }) {
  const progress = useProgress()
  const role = useRole()
  const goals = useGoals()
  const building = usePlanBuilding()
  const [all, setAll] = useState(false)
  const now = planWeek(plan)
  const weeks = plan.weeks.map((w, i) => ({ ...w, items: weekItems(plan, i, progress) }))
  const current = weeks[now].items
  const open = (item: PlanItem) =>
    navigate(
      item.kind === 'session'
        ? `${PAGE_PATH.coaching}/${item.id}`
        : `${PAGE_PATH['question-bank']}/${item.id}?drill=1`,
    )
  return (
    <Modal
      label="Your plan"
      className="items-center justify-center p-4 max-[700px]:p-0"
      onClose={onClose}
    >
      <div className="flex max-h-[min(860px,100%)] w-full max-w-[620px] flex-col overflow-hidden rounded-xl border border-card-border bg-surface shadow-lg max-[700px]:h-full max-[700px]:max-h-none max-[700px]:rounded-none max-[700px]:border-0">
        <div className="flex items-start gap-4 border-b border-card-border px-6 pt-5 pb-4 max-[700px]:px-4">
          <div className="min-w-0 flex-1">
            <h2 className="text-[18px] leading-6 font-semibold tracking-[-0.015em] text-ink-strong">
              Your plan to {formatDay(plan.interviewDate)}
            </h2>
            <p className="mt-1 text-[12.5px] text-card-body">
              {plan.weeks.length} {plan.weeks.length === 1 ? 'week' : 'weeks'} at {plan.weeklyGoal}{' '}
              a week · made {formatDay(plan.createdAt)} ·{' '}
              {plan.by === 'ai'
                ? 'planned by AI'
                : 'planned by rules (the AI planner wasn’t available)'}
            </p>
          </div>
          <button
            type="button"
            aria-label="Close"
            onClick={onClose}
            className="flex size-8 shrink-0 items-center justify-center rounded-md text-icon-muted transition-colors hover:bg-row hover:text-ink-strong"
          >
            <X className="size-4" strokeWidth={2} />
          </button>
        </div>

        <div className="min-h-0 flex-1 overflow-y-auto px-6 pt-4 pb-2 max-[700px]:px-4">
          <p className="text-[13px] leading-normal text-ink">{plan.summary}</p>
          <ol className="mt-4 divide-y divide-card-border border-t border-card-border">
            {weeks.map((w, i) => {
              const done = w.items.filter((x) => x.done).length
              return (
                <li key={i} className="py-3 text-[13px]">
                  <div className="flex items-baseline gap-3 max-[430px]:flex-wrap">
                    <span
                      className={cn(
                        'w-16 shrink-0',
                        i === now ? 'font-semibold text-ink-strong' : 'text-muted',
                      )}
                    >
                      Week {i + 1}
                    </span>
                    <span
                      className={cn('min-w-0 flex-1', i === now && 'font-medium text-ink-strong')}
                    >
                      {w.focus}
                      {i === now && ' · this week'}
                    </span>
                    <span className="text-[12px] text-card-body tabular-nums">
                      {i <= now
                        ? `${done} of ${w.items.length} done`
                        : [
                            w.sessions.length &&
                              `${w.sessions.length} ${w.sessions.length === 1 ? 'session' : 'sessions'}`,
                            w.questions.length &&
                              `${w.questions.length} ${w.questions.length === 1 ? 'question' : 'questions'}`,
                          ]
                            .filter(Boolean)
                            .join(' · ')}
                    </span>
                  </div>
                  {i === now && (
                    <>
                      <ul className="mt-2 ml-[76px] max-[430px]:ml-0">
                        {(all ? current : current.slice(0, VISIBLE)).map((item) => (
                          <li key={item.id}>
                            <PlanRow item={item} onOpen={() => open(item)} />
                          </li>
                        ))}
                      </ul>
                      {current.length > VISIBLE && (
                        <button
                          type="button"
                          aria-expanded={all}
                          onClick={() => setAll((a) => !a)}
                          className="mt-1 ml-[68px] min-h-8 rounded-md px-2 text-[12.5px] text-card-body transition-colors hover:bg-row hover:text-ink-strong max-[430px]:ml-0"
                        >
                          {all ? 'Show fewer' : `Show ${current.length - VISIBLE} more`}
                        </button>
                      )}
                    </>
                  )}
                </li>
              )
            })}
          </ol>
        </div>

        <div className="flex flex-wrap items-center justify-end gap-2 border-t border-card-border px-6 py-3.5 max-[700px]:px-4">
          <button
            type="button"
            onClick={() => navigate(`${TEST_PATH}?new`)}
            className="min-h-9 rounded-lg border border-card-border-hover bg-surface px-3 text-[12.5px] text-ink transition-colors hover:bg-row"
          >
            Retake the test
          </button>
          <button
            type="button"
            disabled={building}
            onClick={() => replan(role, goals, progress)}
            className="min-h-9 rounded-lg border border-card-border-hover bg-surface px-3 text-[12.5px] text-ink transition-colors hover:bg-row disabled:opacity-60"
          >
            {building ? 'Updating…' : 'Update plan'}
          </button>
          <button
            type="button"
            onClick={onClose}
            className="min-h-9 rounded-lg bg-ink-strong px-3.5 text-[12.5px] font-medium text-on-ink transition-colors hover:bg-ink"
          >
            Done
          </button>
        </div>
      </div>
    </Modal>
  )
}

// One item of the week: a study session or a question, ticked once done.
function PlanRow({ item, onOpen }: { item: PlanItem; onOpen: () => void }) {
  const x = item.kind === 'question' ? questionByNumber(item.id) : null
  const title = x ? x.q : `Study: ${findLesson(item.id)?.lesson.title ?? item.id}`
  return (
    <button
      type="button"
      onClick={onOpen}
      className={cn(
        '-mx-2 flex min-h-9 w-[calc(100%+16px)] items-center gap-2.5 rounded-md px-2 text-left text-[13px] transition-colors hover:bg-row',
        item.done ? 'text-muted' : 'text-ink',
      )}
    >
      {item.done ? (
        <>
          <Check className="size-3.5 shrink-0 text-meter" strokeWidth={2.5} />
          <span className="sr-only">Done:</span>
        </>
      ) : (
        <span
          aria-hidden="true"
          className="size-3.5 shrink-0 rounded-[4px] border-[1.5px] border-card-border-hover"
        />
      )}
      {x && (
        <span className="w-[52px] shrink-0 text-[11.5px] tracking-[0.02em] text-muted">
          {x.number}
        </span>
      )}
      <span
        className={cn(
          'min-w-0 flex-1 py-1.5',
          item.done && 'line-through decoration-card-border-hover',
        )}
      >
        {title}
      </span>
    </button>
  )
}
