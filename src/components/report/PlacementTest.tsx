import {
  ArrowRight,
  Check,
  ChevronLeft,
  ClipboardCheck,
  Clock,
  Mic,
  Minus,
  Save,
  X,
} from 'lucide-react'
import { useEffect, useId, useState } from 'react'
import { CHAPTER_SHORT, type Role } from '@/data/curriculum'
import { isWatchOut, scoreAnswer, scoreFromAI, type DrillScore } from '@/data/drill'
import { daysUntil, useGoals } from '@/lib/goals'
import {
  SECONDS_PER_QUESTION,
  selectTest,
  testItems,
  testTopics,
  TEST_SIZE,
  type TestItem,
} from '@/data/placement'
import { formatDay, planApplies, replan, usePlanBuilding } from '@/data/plan'
import type { TestResult } from '@/data/planSchema'
import { recordDrill, savePlacement, useProgress, type Placement } from '@/data/progress'
import type { Question } from '@/data/questions'
import { TIER_LABEL } from '@/data/questionMeta'
import { tierOf } from '@/data/relevance'
import { aiAttempt } from '@/lib/drillAI'
import { useRole } from '@/lib/role'
import { navigate, useLocation } from '@/lib/router'
import { PAGE_PATH, PLAN_PATH, TEST_PATH } from '@/lib/routes'
import { speechSupported, useSpeech } from '@/lib/speech'
import { cn } from '@/lib/utils'
import { Bar, secondaryButton } from './Dashboard'

// The placement test, inside Progress at /progress/test (docs/placement-and-plan.md): a start
// page, then one question at a time, then the results and the plan built from them. It reuses the
// drill's scoring and saving: each answer is an ordinary drill, so the rest of Progress, Weak
// spots and the Question Bank all see it.

const primary =
  'flex min-h-10 items-center justify-center gap-2 rounded-lg bg-ink-strong px-[18px] text-[13.5px] font-medium whitespace-nowrap text-on-ink transition-colors hover:bg-ink disabled:cursor-not-allowed disabled:opacity-50'

export function PlacementTest() {
  const progress = useProgress()
  const role = useRole()
  const { params } = useLocation()
  const test = progress.placement?.role === role ? progress.placement : undefined
  return (
    // The workspace sets its pages' width; the test reads in the narrower column, like a question.
    <div className="report-card mx-auto pt-10 pb-16">
      <div className="mx-auto max-w-[820px]">
        <button
          type="button"
          onClick={() => navigate(PAGE_PATH['report-card'])}
          className="-ml-2 flex min-h-8 items-center gap-1 rounded-md px-2 text-[12.5px] text-card-body transition-colors hover:bg-row hover:text-ink-strong"
        >
          <ChevronLeft className="size-3.5" strokeWidth={2} />
          Progress
        </button>
        {!test || params.has('new') ? (
          <Start role={role} />
        ) : !test.finishedAt ? (
          <Runner test={test} />
        ) : (
          <Results test={test} />
        )}
      </div>
    </div>
  )
}

function Title({ children }: { children: React.ReactNode }) {
  return (
    <h1 className="mt-3 flex items-center gap-3 text-[26px] leading-8 font-semibold text-ink-strong">
      <ClipboardCheck className="size-[26px] shrink-0 text-brand" strokeWidth={1.75} />
      {children}
    </h1>
  )
}

function Start({ role }: { role: Role }) {
  const progress = useProgress()
  const goals = useGoals()
  const days = goals.interviewDate ? daysUntil(goals.interviewDate) : -1
  const start = () => {
    const items = selectTest(role, progress.drills)
    savePlacement(() => ({ role, items, startedAt: Date.now(), byRules: 0 }))
    navigate(TEST_PATH, { replace: true })
  }
  return (
    <>
      <Title>Placement test</Title>
      <p className="mt-4 max-w-[64ch] text-[14px] leading-relaxed text-ink">
        {TEST_SIZE} questions from your {role} list, across every topic on it. Answer each one once,
        out loud or typed, the way you would in the interview. There’s no feedback until the end;{' '}
        {days >= 0
          ? `then your plan for the ${days === 1 ? 'day' : `${days} days`} to ${formatDay(goals.interviewDate!)} is built from what you got right.`
          : 'then, with your interview date set on Progress, your plan is built from what you got right.'}
      </p>
      <ul className="mt-6 divide-y divide-card-border border-y border-card-border text-[13px]">
        {[
          [
            Clock,
            `About an hour. Each question has a ${SECONDS_PER_QUESTION}-second guide; it never cuts you off.`,
          ],
          [Mic, 'Speak your answer with dictation, or type it. Two to four sentences is enough.'],
          [Save, 'Stop whenever you like. Every answer is saved as you go and counts as practice.'],
        ].map(([Icon, text]) => (
          <li key={text as string} className="flex items-center gap-3 py-3">
            <Icon className="size-4 shrink-0 text-icon-muted" strokeWidth={2} />
            {text as string}
          </li>
        ))}
      </ul>
      <p className="mt-3 text-[12px] text-card-body">
        Each answer is scored against the question’s key points: right, partly right or wrong.
      </p>
      <button
        type="button"
        onClick={start}
        className={cn(primary, 'mt-7 min-h-11 px-5 text-[14px]')}
      >
        Start the test
        <ArrowRight className="size-4" strokeWidth={2} />
      </button>
    </>
  )
}

// A drill score for "I don't know": every key point missed.
const blank = (x: Question): DrillScore => ({
  points: (x.keyPoints ?? [])
    .filter((p) => !isWatchOut(p))
    .map((point) => ({ point, result: 'missed' })),
  verdict: 'needs-work',
  by: 'rules',
})

function Runner({ test }: { test: Placement }) {
  const progress = useProgress()
  const role = useRole()
  const goals = useGoals()
  const [pending, setPending] = useState<string[]>([])
  const items = testItems(test, progress.drills)
  const next = items.find((i) => !i.result && !i.dropped && !pending.includes(i.question.id))
  const asked = items.filter((i) => !i.dropped).length
  const answered = items.filter((i) => i.result || pending.includes(i.question.id)).length

  // Every question answered and scored: the test is done (the results replace this screen), and
  // the plan is built from it.
  const finished = !next && !pending.length
  useEffect(() => {
    if (!finished || test.finishedAt) return
    const done = { ...test, finishedAt: Date.now() }
    savePlacement(() => done)
    replan(role, goals, { ...progress, placement: done })
  }, [finished, test, role, goals, progress])

  const submit = (x: Question, answer: string | null) => {
    setPending((p) => [...p, x.id])
    const save = (score: DrillScore, byRules: boolean) => {
      recordDrill(
        x.id,
        {
          verdict: score.verdict,
          points: score.points.map((p) => p.result),
          takeaway: score.takeaway,
        },
        x.q,
      )
      if (byRules) savePlacement((t) => ({ ...t!, byRules: t!.byRules + 1 }))
      setPending((p) => p.filter((id) => id !== x.id))
    }
    if (answer === null) return save(blank(x), false)
    // Scored in the background, so the next question comes up at once.
    void aiAttempt(x, { attempt: 1, final: false, helped: false, history: [], answer }).then(
      (ai) => {
        const fromAI = ai && ai.quality !== 'non_answer' ? scoreFromAI(x, ai) : null
        if (ai?.quality === 'non_answer') save(blank(x), false)
        else save(fromAI ?? scoreAnswer(x, answer), !fromAI)
      },
    )
  }

  return (
    <>
      <Title>Placement test</Title>
      <div className="mt-4 flex items-center justify-between gap-3">
        <p className="text-[13px] text-card-body tabular-nums">
          {next ? `Question ${answered + 1} of ${asked}` : 'Scoring your last answers'}
        </p>
        <button
          type="button"
          onClick={() => navigate(PAGE_PATH['report-card'])}
          className="flex min-h-8 shrink-0 items-center rounded-md px-2 text-[12.5px] text-card-body transition-colors hover:bg-row hover:text-ink-strong"
        >
          Stop for now
        </button>
      </div>
      <Bar value={answered / asked} className="mt-2 h-1" />
      {next ? (
        <Ask key={next.question.id} item={next} role={role} onAnswer={submit} />
      ) : (
        <p role="status" className="enter-fade mt-6 text-[13px] text-card-body">
          Scoring your last {pending.length === 1 ? 'answer' : `${pending.length} answers`}…
        </p>
      )}
      <p className="mt-3 text-[12px] text-card-body">
        Answers save as you go. Results and your plan come at the end.
      </p>
    </>
  )
}

function Ask({
  item,
  role,
  onAnswer,
}: {
  item: TestItem
  role: Role
  onAnswer: (x: Question, answer: string | null) => void
}) {
  const x = item.question
  const id = useId()
  const [text, setText] = useState('')
  const [left, setLeft] = useState(SECONDS_PER_QUESTION)
  const speech = useSpeech()
  useEffect(() => {
    const timer = setInterval(() => setLeft((s) => Math.max(0, s - 1)), 1000)
    return () => clearInterval(timer)
  }, [])
  const answer = (speech.listening ? speech.transcript : text).trim()
  const done = (value: string | null) => {
    speech.stop()
    onAnswer(x, value)
  }
  return (
    <form
      onSubmit={(e) => {
        e.preventDefault()
        if (answer) done(answer)
      }}
      className="enter-fade mt-6 rounded-xl border border-card-border bg-surface px-6 py-5 max-[700px]:px-4"
    >
      <div className="flex items-baseline justify-between gap-3">
        <p className="text-[12px] text-card-body">
          {CHAPTER_SHORT[item.topic]} ·{' '}
          {TIER_LABEL[tierOf(role, x) === 'must-know' ? 'must-know' : 'essential'].label}
        </p>
        <p
          className={cn(
            'text-[13px] tabular-nums',
            left ? 'text-card-body' : 'font-medium text-ink-strong',
          )}
        >
          <span className="sr-only">Time left on this question: </span>
          {Math.floor(left / 60)}:{String(left % 60).padStart(2, '0')}
        </p>
      </div>
      <h2
        id={id}
        className="mt-1.5 text-[20px] leading-7 font-semibold tracking-[-0.015em] text-ink-strong max-[700px]:text-[18px] max-[700px]:leading-[25px]"
      >
        {x.q}
      </h2>
      <label className="mt-5 block text-[12px] text-card-body">
        Your answer
        <span className="relative mt-1.5 block">
          <textarea
            // Each question starts in the answer box
            autoFocus
            aria-describedby={id}
            rows={5}
            value={speech.listening ? speech.transcript : text}
            onChange={(e) => setText(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter' && (e.metaKey || e.ctrlKey) && answer) {
                e.preventDefault()
                done(answer)
              }
            }}
            readOnly={speech.listening}
            placeholder="Say it the way you would in the interview."
            className={cn(
              'block w-full resize-y rounded-lg border border-field-border bg-surface px-3.5 pt-3 text-[14px] leading-normal text-ink placeholder:text-placeholder focus:border-focus',
              speechSupported ? 'pb-14' : 'pb-3',
            )}
          />
          {speechSupported && (
            <button
              type="button"
              aria-pressed={speech.listening}
              onClick={() => {
                if (speech.listening) {
                  speech.stop()
                  setText(speech.transcript)
                } else speech.start(text)
              }}
              className={cn(
                'absolute bottom-2.5 left-2.5 flex h-8 items-center gap-1.5 rounded-full border border-card-border-hover px-3 text-[12.5px] font-medium transition-colors',
                speech.listening ? 'bg-brand-soft text-brand' : 'bg-surface text-ink hover:bg-row',
              )}
            >
              {speech.listening ? (
                <>
                  <span className="size-2 rounded-full bg-brand" aria-hidden="true" />
                  Listening · Stop
                </>
              ) : (
                <>
                  <Mic className="size-4" strokeWidth={2} />
                  Dictate
                </>
              )}
            </button>
          )}
        </span>
      </label>
      {speech.error && (
        <p role="alert" className="mt-2 text-[12.5px] text-ink">
          {speech.error}
        </p>
      )}
      <div className="mt-4 grid grid-cols-[auto_auto] items-center justify-between gap-2 max-[700px]:grid-cols-[minmax(0,1fr)_minmax(0,1.4fr)]">
        <button
          type="button"
          onClick={() => done(null)}
          className={cn(secondaryButton, 'min-h-10 justify-center px-3.5 text-[13px]')}
        >
          I don’t know
        </button>
        <button type="submit" disabled={!answer} className={primary}>
          Submit answer
          <ArrowRight className="size-4" strokeWidth={2} />
        </button>
      </div>
    </form>
  )
}

const RESULT: Record<TestResult, { label: string; Icon: typeof Check }> = {
  right: { label: 'Right', Icon: Check },
  partly: { label: 'Partly right', Icon: Minus },
  wrong: { label: 'Wrong', Icon: X },
}

// Right, partly right and wrong as one thin bar (labelled in words beside it).
function Split({
  right,
  partly,
  total,
  className,
}: {
  right: number
  partly: number
  total: number
  className?: string
}) {
  return (
    <span
      aria-hidden="true"
      className={cn('flex gap-0.5 overflow-hidden rounded-full bg-ink/10', className)}
    >
      <span className="bg-meter" style={{ width: `${total ? (right / total) * 100 : 0}%` }} />
      <span className="bg-meter/45" style={{ width: `${total ? (partly / total) * 100 : 0}%` }} />
    </span>
  )
}

function Results({ test }: { test: Placement }) {
  const progress = useProgress()
  const role = useRole()
  const goals = useGoals()
  const building = usePlanBuilding()
  const items = testItems(test, progress.drills)
  const topics = testTopics(items)
  const sum = (k: TestResult) => topics.reduce((n, t) => n + t[k], 0)
  const [right, partly, wrong] = [sum('right'), sum('partly'), sum('wrong')]
  const answered = right + partly + wrong
  const stopped = topics.filter((t) => t.stopped).map((t) => CHAPTER_SHORT[t.topic])
  const plan = planApplies(progress.plan, role, goals.interviewDate) ? progress.plan! : null
  return (
    <>
      <Title>Placement test results</Title>
      <p className="mt-1.5 text-[12.5px] text-card-body">
        {formatDay(test.startedAt)} · {role} · {answered} answered
        {stopped.length ? ` (${stopped.join(', ')} stopped early)` : ''} ·{' '}
        {test.byRules ? `${test.byRules} scored by key terms, AI wasn’t available` : 'scored by AI'}
      </p>

      <div className="enter-rise mt-6 rounded-xl border border-card-border bg-surface px-5 py-4">
        <p className="text-[13px] text-card-body">
          <span className="text-[20px] leading-7 font-semibold text-ink-strong">{right}</span> right
          · <span className="font-semibold text-ink-strong">{partly}</span> partly right ·{' '}
          <span className="font-semibold text-ink-strong">{wrong}</span> wrong
        </p>
        <Split right={right} partly={partly} total={answered} className="mt-2 h-2" />
        <div className="mt-4 flex flex-wrap items-center gap-3 border-t border-card-border pt-3">
          <p role="status" className="min-w-0 flex-[1_1_320px] text-[13px] text-ink">
            {building
              ? `Building your plan to ${formatDay(goals.interviewDate!)}…`
              : plan
                ? `Your plan to ${formatDay(plan.interviewDate)} is ready: ${plan.weeks.length} ${plan.weeks.length === 1 ? 'week' : 'weeks'} at ${plan.weeklyGoal} a week.`
                : goals.interviewDate && daysUntil(goals.interviewDate) >= 0
                  ? 'Your plan isn’t built yet.'
                  : 'Add your interview date on Progress to get a plan from these results.'}
          </p>
          {plan && !building ? (
            <button type="button" onClick={() => navigate(PLAN_PATH)} className={primary}>
              See your plan
              <ArrowRight className="size-4" strokeWidth={2} />
            </button>
          ) : !building && goals.interviewDate && daysUntil(goals.interviewDate) >= 0 ? (
            <button type="button" onClick={() => replan(role, goals, progress)} className={primary}>
              Build my plan
            </button>
          ) : null}
        </div>
      </div>

      <h2 className="mt-8 text-[15px] font-semibold text-ink-strong">By topic</h2>
      <ul className="mt-3 divide-y divide-card-border border-y border-card-border">
        {topics.map((t) => {
          const n = t.right + t.partly + t.wrong
          return (
            <li
              key={t.topic}
              className="grid grid-cols-[minmax(0,1fr)_minmax(120px,200px)_170px] items-center gap-4 px-1 py-3 max-[600px]:grid-cols-[minmax(0,1fr)_auto] max-[600px]:gap-2"
            >
              <span className="min-w-0 text-[13.5px] font-medium text-ink-strong">
                {t.topic}
                {t.stopped && (
                  <span className="block text-[12px] font-normal text-card-body">
                    Stopped early: study it before more questions
                  </span>
                )}
              </span>
              <Split
                right={t.right}
                partly={t.partly}
                total={n}
                className="h-1.5 max-[600px]:order-last max-[600px]:col-span-2"
              />
              <span className="text-right text-[12.5px] text-card-body tabular-nums">
                {t.right} right · {t.partly} partly · {t.wrong} wrong
              </span>
            </li>
          )
        })}
      </ul>

      <details className="mt-6">
        <summary className="flex min-h-9 cursor-pointer items-center text-[15px] font-semibold text-ink-strong">
          Every answer
        </summary>
        <ul className="mt-2 divide-y divide-card-border border-y border-card-border">
          {items
            .filter((i) => i.result)
            .map(({ question: x, result }) => {
              const { label, Icon } = RESULT[result!]
              return (
                <li key={x.id}>
                  <button
                    type="button"
                    onClick={() => navigate(`${PAGE_PATH['question-bank']}/${x.number}`)}
                    className="flex min-h-11 w-full items-center gap-3 px-1 text-left text-[13px] transition-colors hover:bg-row"
                  >
                    <span className="w-14 shrink-0 text-[11.5px] tracking-[0.02em] text-muted">
                      {x.number}
                    </span>
                    <span className="min-w-0 flex-1 py-2 text-ink">{x.q}</span>
                    <span className="flex shrink-0 items-center gap-1 text-[12px] text-ink">
                      <Icon
                        className={cn(
                          'size-3.5',
                          result === 'right' ? 'text-meter' : 'text-icon-muted',
                        )}
                        strokeWidth={2.5}
                      />
                      {label}
                    </span>
                  </button>
                </li>
              )
            })}
        </ul>
      </details>

      <div className="mt-8 flex flex-wrap gap-2">
        <button
          type="button"
          onClick={() => navigate(`${TEST_PATH}?new`)}
          className={secondaryButton}
        >
          Retake the test
        </button>
        <button
          type="button"
          onClick={() => navigate(PAGE_PATH['report-card'])}
          className={secondaryButton}
        >
          Back to Progress
        </button>
      </div>
    </>
  )
}
