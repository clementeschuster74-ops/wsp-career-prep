import {
  ArrowRight,
  Check,
  ChevronLeft,
  ClipboardCheck,
  Clock,
  LibraryBig,
  ListChecks,
  Mic,
  Minus,
  Save,
  X,
} from 'lucide-react'
import { Fragment, useEffect, useId, useState } from 'react'
import { CHAPTER_SHORT, type Chapter, type Role } from '@/data/curriculum'
import { isWatchOut, scoreAnswer, scoreFromAI, type DrillScore } from '@/data/drill'
import { daysUntil, useGoals } from '@/lib/goals'
import {
  SECONDS_PER_QUESTION,
  selectTest,
  testItems,
  testTopics,
  type TestItem,
} from '@/data/placement'
import { formatDay, planApplies, replan, usePlanBuilding } from '@/data/plan'
import type { TestResult } from '@/data/planSchema'
import {
  progressWriteGuard,
  recordDrill,
  savePlacement,
  useProgress,
  type Placement,
} from '@/data/progress'
import { chapterOf, questionById, type QuestionInfo as Question } from '@/data/questionIndex'
import { TIER_LABEL } from '@/data/questionMeta'
import { tierOf } from '@/data/relevance'
import { aiAttempt } from '@/lib/drillAI'
import { useRole } from '@/lib/role'
import { navigate, useLocation } from '@/lib/router'
import { PAGE_PATH, PLAN_PATH, TEST_PATH } from '@/lib/routes'
import { speechSupported, useSpeech } from '@/lib/speech'
import { cn } from '@/lib/utils'
import { Bar } from './Dashboard'
import { primaryButton, quietButton, secondaryButton } from '@/components/shared/buttons'

// The placement test, inside Progress at /progress/test (docs/CURRENT_STATE.md): a start
// page, then one question at a time, then the results and the plan built from them. It reuses the
// drill's scoring and saving: each answer is an ordinary drill, so the rest of Progress, Weak
// spots and the Question Bank all see it.

// The test's size of the app's primary button, matching I don't know beside it.
const primary = cn(primaryButton, 'min-h-10 gap-2 px-[18px] text-[13.5px]')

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
          className={cn(quietButton, 'touch-target -ml-2.5')}
        >
          <ChevronLeft className="size-3.5" strokeWidth={2} />
          Home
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

// The workspace's h1 rule sets the title's size and its icon's.
function Title({ children }: { children: React.ReactNode }) {
  return (
    <h1 className="mt-3 flex items-center gap-3 text-ink-strong">
      <ClipboardCheck className="shrink-0" strokeWidth={1.75} />
      {children}
    </h1>
  )
}

function Start({ role }: { role: Role }) {
  const progress = useProgress()
  const goals = useGoals()
  const days = goals.interviewDate ? daysUntil(goals.interviewDate) : -1
  const items = selectTest(role, progress.drills)
  // The topics it covers, in the order they're first asked, with how many questions each.
  const topics = new Map<string, number>()
  for (const id of items) {
    const topic = chapterOf(questionById(id)!)
    topics.set(topic, (topics.get(topic) ?? 0) + 1)
  }
  // Starting again replaces the role's last test; its answers stay as practice.
  const last = progress.placement?.role === role ? progress.placement : undefined
  const start = () => {
    savePlacement(() => ({ role, items, startedAt: Date.now(), byRules: 0 }))
    navigate(TEST_PATH, { replace: true })
  }
  const facts = [
    {
      icon: LibraryBig,
      title: `${items.length} questions`,
      // A topic and its count never split across lines.
      detail: [...topics].map(([topic, n], i) => (
        <Fragment key={topic}>
          {i > 0 && ' · '}
          <span className="whitespace-nowrap">
            {CHAPTER_SHORT[topic as Chapter] ?? topic} {n}
          </span>
        </Fragment>
      )),
    },
    {
      icon: Clock,
      title: 'About an hour',
      detail: `Each question has a ${SECONDS_PER_QUESTION}-second guide; it never cuts you off.`,
    },
    {
      icon: Mic,
      title: 'Out loud or typed',
      detail: 'Speak your answer with dictation, or type it. Two to four sentences is enough.',
    },
    {
      icon: ListChecks,
      title: 'Scored at the end',
      detail:
        'Each answer is scored against the question’s key points: right, partly right or wrong. There’s no feedback until you finish.',
    },
    {
      icon: Save,
      title: 'Stop whenever you like',
      detail: 'Every answer is saved as you go and counts as practice.',
    },
  ]
  return (
    <>
      <Title>Placement test</Title>
      <p className="mt-3 max-w-[64ch] text-[14px] leading-relaxed text-ink">
        {items.length} questions from your {role} list, each answered once, the way you would in the
        interview.{' '}
        {days >= 0
          ? `Then your plan for the ${days === 1 ? 'day' : `${days} days`} to ${formatDay(goals.interviewDate!)} is built from what you got right.`
          : 'Then, with your interview date set on Home, your plan is built from what you got right.'}
      </p>
      {/* One fact per row: what it is, then the detail; side by side when there's room */}
      <dl className="mt-8 divide-y divide-card-border border-y border-card-border">
        {facts.map(({ icon: Icon, title, detail }) => (
          <div
            key={title}
            className="grid grid-cols-[16px_190px_minmax(0,1fr)] items-baseline gap-x-3 gap-y-1 py-3.5 max-[700px]:grid-cols-[16px_minmax(0,1fr)]"
          >
            <Icon
              aria-hidden="true"
              className="size-4 translate-y-[3px] self-start text-icon-muted"
              strokeWidth={2}
            />
            <dt className="text-[13.5px] leading-5 font-medium text-ink-strong">{title}</dt>
            <dd className="text-[13px] leading-5 text-card-body max-[700px]:col-start-2">
              {detail}
            </dd>
          </div>
        ))}
      </dl>
      <div className="mt-8 flex flex-wrap items-center gap-x-5 gap-y-3">
        <button type="button" onClick={start} className={cn(primary, 'min-h-11 px-5 text-[14px]')}>
          {last ? 'Start again' : 'Start the test'}
          <ArrowRight aria-hidden="true" className="size-4" strokeWidth={2} />
        </button>
        {last && (
          <p className="min-w-0 flex-[1_1_260px] text-[12.5px] leading-5 text-card-body">
            This replaces your test from {formatDay(last.startedAt)}. Its answers stay in your
            practice.
          </p>
        )}
      </div>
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
    const valid = progressWriteGuard(x.id)
    setPending((p) => [...p, x.id])
    const save = (score: DrillScore, byRules: boolean) => {
      if (!valid()) return setPending((p) => p.filter((id) => id !== x.id))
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
    void aiAttempt(x, { attempt: 1, final: false, helped: false, history: [], answer }, valid).then(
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
          className={cn(quietButton, 'shrink-0')}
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
  // Submitted while dictating: the last words are transcribed first, then it goes.
  const done = async (value: string | null) => {
    if (speech.transcribing) return
    if (value !== null && speech.listening) value = (await speech.stop()).trim() || value
    else speech.abort()
    onAnswer(x, value)
  }
  return (
    <form
      onSubmit={(e) => {
        e.preventDefault()
        if (answer) void done(answer)
      }}
      className="enter-fade mt-6 rounded-xl border border-card-border bg-surface px-6 py-5 max-[700px]:px-4"
    >
      <div className="flex items-baseline justify-between gap-3">
        <p className="text-[12px] text-card-body">
          {CHAPTER_SHORT[item.topic]} ·{' '}
          {TIER_LABEL[tierOf(role, x) === 'always' ? 'always' : 'usually'].label}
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
                void done(answer)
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
                if (speech.listening) void speech.stop().then(setText)
                else speech.start(text)
              }}
              className={cn(
                'absolute bottom-2.5 left-2.5 flex h-8 items-center gap-1.5 rounded-full border border-card-border-hover px-3 text-[12.5px] font-medium transition-colors',
                speech.listening ? 'bg-brand-soft text-brand' : 'bg-surface text-ink hover:bg-row',
              )}
            >
              {speech.transcribing ? (
                'Transcribing…'
              ) : speech.listening ? (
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
          onClick={() => void done(null)}
          className={cn(secondaryButton, 'min-h-10 text-[13px]')}
        >
          I don’t know
        </button>
        <button type="submit" disabled={!answer || speech.transcribing} className={primary}>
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
      <span className="bg-progress" style={{ width: `${total ? (right / total) * 100 : 0}%` }} />
      <span
        className="bg-progress/45"
        style={{ width: `${total ? (partly / total) * 100 : 0}%` }}
      />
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
                  : 'Add your interview date on Home to get a plan from these results.'}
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
                          result === 'right' ? 'text-progress' : 'text-icon-muted',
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
          Back to Home
        </button>
      </div>
    </>
  )
}
