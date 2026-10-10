import { ArrowLeft, ArrowRight, Check } from 'lucide-react'
import { useEffect, useLayoutEffect, useRef, useState, type ReactNode } from 'react'
import wspLogo from '@/assets/wsp-logo.svg'
import wspLogoDark from '@/assets/wsp-logo-dark.svg'
import { primaryButton, quietButton } from '@/components/shared/buttons'
import { ROLES } from '@/data/curriculum'
import { setGoals, useGoals } from '@/lib/goals'
import { cleanName, setLearner, useLearner } from '@/lib/learner'
import { play } from '@/lib/motion'
import { setRole, useRole } from '@/lib/role'
import { currentUrl } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { cn } from '@/lib/utils'

// A landing moment before the app, once per browser session, when it opens on Progress (a deep
// link or a reload mid-task goes straight in). The first time, a short setup: a welcome, then
// the student's name, role and interview date, one at a time. After that, a welcome back by name.
const SEEN = 'welcomed'

function welcomeDue() {
  try {
    if (sessionStorage.getItem(SEEN)) return false
  } catch {
    // Storage can be blocked; then it shows on each landing.
  }
  return ['/', PAGE_PATH['report-card']].includes(currentUrl().pathname)
}

export function Welcome({ children }: { children: ReactNode }) {
  const [due, setDue] = useState(welcomeDue)
  const { name, declined } = useLearner()
  // Setup counts as done once a name is saved or skipped (at its last step), so a setup left
  // midway starts over, with the role and date already chosen kept.
  const [firstRun] = useState(!name && !declined)
  const enter = () => {
    try {
      sessionStorage.setItem(SEEN, '1')
    } catch {
      // The app still opens; it may welcome again on the next landing.
    }
    setDue(false)
  }
  if (!due) return children
  return firstRun ? <Setup onEnter={enter} /> : <Return onEnter={enter} />
}

// The type: Display for the welcome itself, a smaller headline for each setup question, and the
// line under them.
const display =
  'text-[clamp(52px,9vw,96px)] leading-[1.02] font-semibold tracking-[-0.04em] text-balance break-words text-ink-strong'
const question =
  'text-[clamp(34px,5vw,56px)] leading-[1.08] font-semibold tracking-[-0.035em] text-balance text-ink-strong'
const subline = 'max-w-[34ch] text-[clamp(18px,2vw,22px)] leading-snug text-card-body'
const big = 'min-h-12 px-6 text-[15px]'
// The quiet ones beside them (Back, Skip, Not sure yet) sit a little tighter.
const small = cn(quietButton, 'min-h-12 px-4 text-[15px]')

// The welcome's own full screen: the logo (and setup's step count) at the top, and the content
// anchored a little below, so it stays put as the steps change.
function Screen({ aside, children }: { aside?: ReactNode; children: ReactNode }) {
  const screen = useRef<HTMLElement>(null)
  // One calm fade in (none under reduced motion).
  useLayoutEffect(() => play(screen.current, [{ opacity: 0 }, { opacity: 1 }], 'disclosure'), [])
  return (
    <main ref={screen} className="min-h-dvh bg-page px-4 pt-7 pb-16 sm:px-8">
      <div className="mx-auto w-full max-w-[760px]">
        <div className="flex min-h-11 items-center justify-between gap-4">
          <img src={wspLogo} alt="Wall Street Prep" className="h-5 w-fit dark:hidden" />
          <img src={wspLogoDark} alt="Wall Street Prep" className="hidden h-5 w-fit dark:block" />
          {aside}
        </div>
        <div className="mt-[clamp(48px,14vh,152px)]">{children}</div>
      </div>
    </main>
  )
}

// Each step slides in from the side it comes from (a calm 12px), fading; none under reduced motion.
function useStepIn(key: unknown, from: number) {
  const ref = useRef<HTMLDivElement>(null)
  const first = useRef(true)
  useLayoutEffect(() => {
    if (first.current) return void (first.current = false)
    play(
      ref.current,
      [
        { opacity: 0, transform: `translateX(${from * 12}px)` },
        { opacity: 1, transform: 'none' },
      ],
      'disclosure',
    )
  }, [key])
  return ref
}

const STEPS = ['intro', 'name', 'role', 'date', 'done'] as const
type Step = (typeof STEPS)[number]
// The three questions are counted; the welcome and the finish aren't.
const ASKED = 3

function Setup({ onEnter }: { onEnter: () => void }) {
  const [at, setAt] = useState(0)
  const [from, setFrom] = useState(1)
  const [name, setName] = useState('')
  const step: Step = STEPS[at]
  const ref = useStepIn(at, from)
  const go = (by: number) => {
    setFrom(by)
    setAt((i) => i + by)
  }
  const back = (
    <button type="button" onClick={() => go(-1)} className={cn(small, 'gap-1.5')}>
      <ArrowLeft className="size-4" strokeWidth={2} />
      Back
    </button>
  )
  const counted = at >= 1 && at <= ASKED
  return (
    <Screen
      aside={
        // A quiet count, in the top bar so nothing moves when it shows
        <div
          className={cn('flex items-center gap-3', !counted && 'invisible')}
          aria-hidden={!counted}
        >
          <span className="flex gap-1.5" aria-hidden="true">
            {Array.from({ length: ASKED }, (_, i) => (
              <span
                key={i}
                className={cn(
                  'h-1.5 w-4 rounded-full transition-colors sm:w-6',
                  i < at ? 'bg-meter' : 'bg-ink/10',
                )}
              />
            ))}
          </span>
          <span className="text-[13px] whitespace-nowrap text-muted tabular-nums">
            {Math.min(at, ASKED)} of {ASKED}
          </span>
        </div>
      }
    >
      <div ref={ref} key={step}>
        {step === 'intro' && (
          <>
            <h1 className={display}>Welcome to WSP Interview Prep.</h1>
            <p className={cn(subline, 'mt-6')}>
              Built on Wall Street Prep’s 2,020 interview questions. Say your answers out loud, get
              honest feedback, and see what to study next.
            </p>
            <div className="mt-10">
              <button
                type="button"
                autoFocus
                onClick={() => go(1)}
                className={cn(primaryButton, big, 'gap-2')}
              >
                Get started
                <ArrowRight className="size-4" strokeWidth={2} />
              </button>
            </div>
          </>
        )}
        {step === 'name' && (
          <NameForm
            initial={name}
            onSave={(n) => {
              setName(n)
              go(1)
            }}
            other={
              <button
                type="button"
                onClick={() => {
                  setName('')
                  go(1)
                }}
                className={small}
              >
                Skip
              </button>
            }
            back={back}
          />
        )}
        {step === 'role' && <RoleStep back={back} onNext={() => go(1)} />}
        {step === 'date' && (
          <DateStep
            back={back}
            onNext={() => {
              // Setup is done: the name (or that it was skipped) is kept from here.
              setLearner({ name, declined: !name })
              go(1)
            }}
          />
        )}
        {step === 'done' && <Done name={name} back={back} onEnter={onEnter} />}
      </div>
    </Screen>
  )
}

// The name, asked by setup and by Change name on the welcome back: the full name as typed,
// trimmed and with repeated spaces collapsed.
function NameForm({
  initial,
  onSave,
  other,
  back,
}: {
  initial: string
  onSave: (name: string) => void
  other: ReactNode
  back?: ReactNode
}) {
  const [draft, setDraft] = useState(initial)
  return (
    <form
      onSubmit={(e) => {
        e.preventDefault()
        if (cleanName(draft)) onSave(cleanName(draft))
      }}
    >
      <h1 className={question}>
        <label htmlFor="learner-name">What should we call you?</label>
      </h1>
      <input
        id="learner-name"
        type="text"
        autoComplete="given-name"
        maxLength={24}
        aria-describedby="learner-name-hint"
        autoFocus
        value={draft}
        onChange={(e) => setDraft(e.target.value)}
        className="mt-8 block h-12 w-80 max-w-full rounded-lg border border-control-border bg-surface px-4 text-[18px] text-ink-strong"
      />
      <p id="learner-name-hint" className="mt-3 text-[13px] text-muted">
        Saved on this device only.
      </p>
      <Actions back={back}>
        <button type="submit" disabled={!cleanName(draft)} className={cn(primaryButton, big)}>
          Continue
        </button>
        {other}
      </Actions>
    </form>
  )
}

function Actions({ back, children }: { back?: ReactNode; children: ReactNode }) {
  return (
    <div className="mt-10 flex flex-wrap items-center gap-2 sm:gap-3">
      {back}
      {children}
    </div>
  )
}

// The role, the same setting as the "Preparing for" picker: choosing one sets it.
function RoleStep({ back, onNext }: { back: ReactNode; onNext: () => void }) {
  const role = useRole()
  return (
    <form
      onSubmit={(e) => {
        e.preventDefault()
        onNext()
      }}
      // Enter on a choice goes on, as in a text field
      onKeyDown={(e) => {
        if (e.key !== 'Enter' || (e.target as HTMLInputElement).type !== 'radio') return
        e.preventDefault()
        onNext()
      }}
    >
      <h1 id="role-question" className={question}>
        What are you preparing for?
      </h1>
      <p className={cn(subline, 'mt-4')}>
        It shapes your question list and your level. You can change it any time.
      </p>
      <div
        role="radiogroup"
        aria-labelledby="role-question"
        className="mt-8 grid max-w-[560px] gap-2 sm:grid-cols-2"
      >
        {ROLES.map((r) => (
          <label
            key={r}
            className={cn(
              'flex min-h-12 cursor-pointer items-center justify-between gap-3 rounded-lg border px-4 text-[15px] transition-colors has-[:focus-visible]:outline-2 has-[:focus-visible]:outline-offset-3 has-[:focus-visible]:outline-focus',
              r === role
                ? 'border-brand bg-brand-soft font-medium text-brand'
                : 'border-card-border bg-surface text-ink hover:bg-row',
            )}
          >
            <input
              type="radio"
              name="role"
              value={r}
              checked={r === role}
              autoFocus={r === role}
              onChange={() => setRole(r)}
              className="sr-only"
            />
            {r}
            {r === role && <Check className="size-4 shrink-0" strokeWidth={2.25} />}
          </label>
        ))}
      </div>
      <Actions back={back}>
        <button type="submit" className={cn(primaryButton, big)}>
          Continue
        </button>
      </Actions>
    </form>
  )
}

// The interview date, the same one Progress counts down to (lib/goals); optional.
function DateStep({ back, onNext }: { back: ReactNode; onNext: () => void }) {
  const goals = useGoals()
  const [date, setDate] = useState(goals.interviewDate ?? '')
  const today = new Date(Date.now() - new Date().getTimezoneOffset() * 60_000)
    .toISOString()
    .slice(0, 10)
  return (
    <form
      onSubmit={(e) => {
        e.preventDefault()
        if (!date) return
        setGoals({ ...goals, interviewDate: date })
        onNext()
      }}
    >
      <h1 className={question}>
        <label htmlFor="interview-date">When is your interview?</label>
      </h1>
      <p id="interview-date-hint" className={cn(subline, 'mt-4')}>
        Progress counts down to it, and the placement test plans your weeks around it.
      </p>
      <input
        id="interview-date"
        type="date"
        min={today}
        aria-describedby="interview-date-hint"
        autoFocus
        value={date}
        onChange={(e) => setDate(e.target.value)}
        className="mt-8 block h-12 w-60 max-w-full rounded-lg border border-control-border bg-surface px-4 text-[18px] text-ink-strong"
      />
      <Actions back={back}>
        <button type="submit" disabled={!date} className={cn(primaryButton, big)}>
          Continue
        </button>
        <button type="button" onClick={onNext} className={small}>
          Not sure yet
        </button>
      </Actions>
    </form>
  )
}

function Done({ name, back, onEnter }: { name: string; back: ReactNode; onEnter: () => void }) {
  const role = useRole()
  const { interviewDate } = useGoals()
  const when =
    interviewDate &&
    new Date(`${interviewDate}T00:00`).toLocaleDateString('en-US', {
      weekday: 'short',
      month: 'short',
      day: 'numeric',
    })
  return (
    <>
      <h1 className={display}>You’re set{name ? `, ${name}` : ''}.</h1>
      <p className={cn(subline, 'mt-6')}>
        Preparing for {role}.{when ? ` Interview on ${when}.` : ''}
      </p>
      <Actions back={back}>
        <button
          type="button"
          autoFocus
          onClick={onEnter}
          className={cn(primaryButton, big, 'gap-2')}
        >
          Go to Progress
          <ArrowRight className="size-4" strokeWidth={2} />
        </button>
      </Actions>
    </>
  )
}

// Every later landing: a welcome back by name. Enter or Escape goes in; the name can be changed.
function Return({ onEnter }: { onEnter: () => void }) {
  const { name } = useLearner()
  const [editing, setEditing] = useState(false)
  const ref = useStepIn(editing, editing ? 1 : -1)
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.defaultPrevented || e.isComposing) return
      if (e.key === 'Escape') {
        e.preventDefault()
        if (editing) setEditing(false)
        else onEnter()
      } else if (e.key === 'Enter' && !editing && !(e.target as Element).closest?.('button')) {
        onEnter()
      }
    }
    document.addEventListener('keydown', onKeyDown)
    return () => document.removeEventListener('keydown', onKeyDown)
  })
  return (
    <Screen>
      <div ref={ref} key={String(editing)}>
        {editing ? (
          <NameForm
            initial={name}
            onSave={(n) => {
              setLearner({ name: n, declined: false })
              onEnter()
            }}
            other={
              <button type="button" onClick={() => setEditing(false)} className={small}>
                Cancel
              </button>
            }
          />
        ) : (
          <>
            <h1 className={display}>Welcome back{name ? `, ${name}` : ''}.</h1>
            <p className={cn(subline, 'mt-6')}>Ready to get started?</p>
            <Actions>
              <button
                type="button"
                autoFocus
                onClick={onEnter}
                className={cn(primaryButton, big, 'gap-2')}
              >
                Let’s go
                <ArrowRight className="size-4" strokeWidth={2} />
              </button>
              <button type="button" onClick={() => setEditing(true)} className={small}>
                {name ? 'Change name' : 'Add your name'}
              </button>
            </Actions>
          </>
        )}
      </div>
    </Screen>
  )
}
