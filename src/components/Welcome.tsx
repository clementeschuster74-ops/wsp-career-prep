import { ArrowLeft, ArrowRight } from 'lucide-react'
import {
  useEffect,
  useLayoutEffect,
  useRef,
  useState,
  type ReactNode,
  type SyntheticEvent,
} from 'react'
import loginArt from '@/assets/home/login-hero.webp'
import wspLogoDark from '@/assets/wsp-logo-dark.svg'
import {
  brandButton,
  primaryButton,
  quietButton,
  secondaryButton,
} from '@/components/shared/buttons'
import { ROLES } from '@/data/curriculum'
import { useProgress } from '@/data/progress'
import { setGoals, useGoals } from '@/lib/goals'
import { cleanName, graphemes, NAME_MAX, setLearner, useLearner } from '@/lib/learner'
import { play } from '@/lib/motion'
import { roleChosen, setRole, useRole } from '@/lib/role'
import { currentUrl } from '@/lib/router'
import { movedHome, PAGE_PATH } from '@/lib/routes'
import { cn } from '@/lib/utils'

// The log-in before the app, once per tab, when it opens on Home (a deep link, a Home link with a
// query, or a reload mid-task goes straight in). There are no accounts yet, so it is a demo: any
// email and password is accepted, and neither is read, saved or sent. A new student logs in, then
// a short setup: name, role and interview date, one at a time. Anyone who has used the app before
// gets a welcome back, by name if they gave one.
const SEEN = 'welcomed'

function welcomeDue() {
  try {
    if (sessionStorage.getItem(SEEN)) return false
  } catch {
    // Storage can be blocked; then it shows on each landing.
  }
  // On a landing: the root or Home, at its address or an old one (/progress)
  const url = currentUrl()
  const path = movedHome(url.pathname) ?? url.pathname
  return ['/', PAGE_PATH['report-card']].includes(path) && !url.search
}

// New means nothing saved yet: no name or skip, and no progress, goals or role from earlier use.
function isNew(name: string, declined: boolean) {
  if (name || declined) return false
  try {
    return !['question-progress', 'goals', 'role'].some((key) => localStorage.getItem(key))
  } catch {
    return true
  }
}

export function Welcome({ children }: { children: ReactNode }) {
  const [due, setDue] = useState(welcomeDue)
  const { name, declined } = useLearner()
  const [firstRun] = useState(() => isNew(name, declined))
  const [started, setStarted] = useState(false)
  const enter = () => {
    try {
      sessionStorage.setItem(SEEN, '1')
    } catch {
      // The app still opens; it may welcome again on the next landing.
    }
    setDue(false)
  }
  if (!due) return children
  if (!firstRun) return <Return onEnter={enter} />
  // The log-in leads into setup; setup's first Back returns to it.
  return started ? (
    <Setup onEnter={enter} onLeave={() => setStarted(false)} />
  ) : (
    <Landing onStart={() => setStarted(true)} />
  )
}

// The type: Display for the welcome itself, a smaller headline for each setup question, and the
// line under them.
const display =
  'leading-[1.02] font-semibold tracking-[-0.04em] text-balance break-words hyphens-auto text-ink-strong'
// The size goes first in cn(): after the line height, tailwind-merge would drop it.
const displaySize = 'text-[clamp(36px,4vw,48px)]'
const question =
  'text-[clamp(30px,3vw,36px)] leading-[1.08] font-semibold tracking-[-0.035em] text-balance text-ink-strong'
const subline = 'max-w-[34ch] text-[clamp(17px,1.6vw,19px)] leading-snug text-card-body'
const big = 'min-h-12 px-5 text-[15px] sm:px-6'
// The quiet ones beside them (Skip, Not sure yet, Back) sit a little tighter.
const small = cn(quietButton, 'min-h-12 px-4 text-[15px]')
// Change role and Change name on the welcome back: outlined, the same height.
const change = cn(secondaryButton, 'min-h-12 px-5 text-[15px]')

// The welcome's own full screen. On a wide window it is split: the student art fills the left
// side, with the logo over it, and the log-in or the setup step sits on the plain page at the
// right. Narrower, the art is a banner across the top, the logo on its clear side, and the step
// is on the page under it. The log-in is as tall as what it holds (`center`); a setup step keeps
// one height, so it stays put as the steps change.
// Buttons are pills, as everywhere; fields and choices take the 8px corner.
function Screen({
  aside,
  center,
  children,
}: {
  aside?: ReactNode
  center?: boolean
  children: ReactNode
}) {
  const form = useRef<HTMLDivElement>(null)
  // One calm fade in of the form side (none under reduced motion). The art holds still, so moving
  // between log-in and setup doesn't blink it.
  useLayoutEffect(() => play(form.current, [{ opacity: 0 }, { opacity: 1 }], 'disclosure'), [])
  return (
    <main className="grid min-h-dvh grid-rows-[auto_1fr] bg-page lg:grid-cols-[54%_1fr] lg:grid-rows-1">
      <div className="login-art relative isolate m-3 mb-0 flex h-[24dvh] min-h-32 items-center justify-end overflow-hidden rounded-card p-5 pt-[calc(1.25rem+env(safe-area-inset-top))] lg:m-0 lg:h-auto lg:items-start lg:justify-start lg:rounded-none lg:p-10">
        <img
          src={loginArt}
          alt=""
          width={1672}
          height={941}
          decoding="async"
          className="pointer-events-none absolute inset-0 -z-10 size-full object-cover object-[left_20%] lg:object-left"
        />
        <img src={wspLogoDark} alt="Wall Street Prep" className="h-6 w-fit lg:h-7" />
      </div>
      <div
        ref={form}
        className="flex min-w-0 flex-col px-4 sm:px-8 lg:justify-center lg:border-l lg:border-card-border lg:py-8"
      >
        <div
          className={cn(
            'welcome-card mx-auto flex w-full max-w-[520px] flex-1 flex-col lg:max-w-[400px] lg:flex-none',
            !center && 'lg:min-h-[30rem]',
          )}
        >
          {aside && <div className="flex min-h-11 justify-end pt-4 lg:pt-0">{aside}</div>}
          <div
            className={
              center
                ? 'my-auto py-8 lg:my-0 lg:py-0'
                : 'mt-[clamp(24px,8vh,120px)] pb-8 lg:mt-4 lg:pb-0'
            }
          >
            {children}
          </div>
        </div>
      </div>
    </main>
  )
}

// A form that runs `onSubmit` itself, from its submit button and from Enter in a field, after the
// browser's own checks. A sandboxed preview (the desktop app's file pane) blocks form submission,
// so the submit event never fires there and the log-in would do nothing.
function Form({
  onSubmit,
  className,
  children,
}: {
  onSubmit: () => void
  className?: string
  children: ReactNode
}) {
  const form = useRef<HTMLFormElement>(null)
  const run = (e: SyntheticEvent) => {
    e.preventDefault()
    if (form.current?.reportValidity()) onSubmit()
  }
  return (
    <form
      ref={form}
      className={className}
      onSubmit={run}
      onClick={(e) => {
        if ((e.target as Element).closest('button[type="submit"]')) run(e)
      }}
      onKeyDown={(e) => {
        if (e.key === 'Enter' && !e.nativeEvent.isComposing && e.target instanceof HTMLInputElement)
          run(e)
      }}
    >
      {children}
    </form>
  )
}

// The buttons under each step, pinned to the bottom of the screen when the step is taller than it
// (a phone, or 200% zoom), so Continue is always in reach. The main action comes first and stays
// in the same place on every step; Back sits at the end (its label hidden on narrow screens).
function Actions({ back, children }: { back?: ReactNode; children: ReactNode }) {
  return (
    // Content scrolling under it fades out above it rather than being cut mid-line
    <div className="sticky bottom-0 mt-6 flex flex-wrap items-center gap-2 bg-(--welcome-bg) pt-4 pb-[max(1rem,env(safe-area-inset-bottom))] before:pointer-events-none before:absolute before:inset-x-0 before:bottom-full before:h-6 before:bg-linear-to-b before:from-transparent before:to-(--welcome-bg) sm:gap-3 lg:pb-0">
      {children}
      {back && <span className="ml-auto">{back}</span>}
    </div>
  )
}

// Focus on a screen's main button as it opens, without the ring a mouse user didn't ask for (the
// ring still shows once they use the keyboard).
function useQuietFocus<T extends HTMLElement>() {
  const ref = useRef<T>(null)
  useEffect(() => ref.current?.focus({ focusVisible: false } as FocusOptions), [])
  return ref
}

// "Welcome back, Clemente.": a long name steps the size down, and the full stop stays with the
// name's last letter, so it never sits alone on a line.
function Greeting({ lead, name }: { lead: string; name: string }) {
  const letters = graphemes(name)
  return (
    <h1
      className={cn(letters.length > 12 ? 'text-[clamp(30px,3.4vw,40px)]' : displaySize, display)}
    >
      {lead}
      {name && `, ${letters.slice(0, -1).join('')}`}
      <span className="whitespace-nowrap">{letters.at(-1)}.</span>
    </h1>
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
  }, [key, from])
  return ref
}

// The log-in: an email and a password, both required and neither checked, read, saved or sent (the
// fields are the browser's own; submitting only goes on). A line under the button says so. The
// email field takes focus as it opens.
// Its focus is the field's own edge in the focus color with a soft halo (index.css), not a ring
// standing off it.
const field =
  'welcome-field block h-12 max-w-full rounded-lg border border-control-border bg-surface px-4 text-[16px] text-ink-strong'
function LogInForm({ onLogIn }: { onLogIn: () => void }) {
  const email = useQuietFocus<HTMLInputElement>()
  return (
    <Form onSubmit={onLogIn} className="mt-8 flex max-w-[400px] flex-col gap-4 lg:max-w-none">
      <label className="text-[14px] font-medium text-ink">
        Email
        <input
          ref={email}
          type="text"
          inputMode="email"
          autoComplete="off"
          required
          className={cn(field, 'mt-1.5 w-full')}
        />
      </label>
      <label className="text-[14px] font-medium text-ink">
        Password
        <input type="password" autoComplete="off" required className={cn(field, 'mt-1.5 w-full')} />
      </label>
      <button type="submit" className={cn(brandButton, big, 'mt-2 w-full gap-2')}>
        Log in
        <ArrowRight className="size-4" strokeWidth={2} />
      </button>
      <p className="mt-2 border-t border-card-border pt-4 text-[13px] leading-snug text-muted">
        Demo log-in: any email and password works. Nothing you type here is saved or sent.
      </p>
    </Form>
  )
}

// A new student's first screen: the log-in leads into setup.
function Landing({ onStart }: { onStart: () => void }) {
  return (
    <Screen center>
      <h1 className={question}>Log in</h1>
      <p className={cn(subline, 'mt-3')}>Wall Street Prep Interview Prep</p>
      <LogInForm onLogIn={onStart} />
    </Screen>
  )
}

const STEPS = ['name', 'role', 'date', 'done'] as const
// The three questions are counted; the finish isn't.
const ASKED = 3

function Setup({ onEnter, onLeave }: { onEnter: () => void; onLeave: () => void }) {
  const [at, setAt] = useState(0)
  const [from, setFrom] = useState(1)
  const [name, setName] = useState('')
  const step = STEPS[at]
  const ref = useStepIn(at, from)
  const go = (by: number) => {
    if (at + by < 0) return onLeave()
    setFrom(by)
    setAt(at + by)
  }
  const back = (
    <button
      type="button"
      onClick={() => go(-1)}
      className={cn(small, 'gap-1.5 max-[400px]:px-3.5')}
    >
      <ArrowLeft className="size-4" strokeWidth={2} />
      <span className="max-[400px]:sr-only">Back</span>
    </button>
  )
  const counted = at < ASKED
  return (
    <Screen
      aside={
        // A quiet count, in the top bar so nothing moves when it goes
        <div
          className={cn('flex items-center gap-3', !counted && 'invisible')}
          aria-hidden={!counted}
        >
          {/* The dots go below 360px, where they'd push the count off the screen */}
          <span className="flex gap-1.5 max-[360px]:hidden" aria-hidden="true">
            {Array.from({ length: ASKED }, (_, i) => (
              <span
                key={i}
                className={cn(
                  'h-1.5 w-4 rounded-full transition-colors motion-reduce:transition-none sm:w-6',
                  i <= at ? 'bg-meter' : 'bg-ink/10',
                )}
              />
            ))}
          </span>
          <span className="text-[13px] whitespace-nowrap text-muted tabular-nums">
            {Math.min(at + 1, ASKED)} of {ASKED}
          </span>
        </div>
      }
    >
      <div ref={ref} key={step}>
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
// trimmed and with repeated spaces collapsed, up to 24 characters as people count them.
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
    <Form
      onSubmit={() => {
        if (cleanName(draft)) onSave(cleanName(draft))
      }}
    >
      <h1 className={question}>
        <label htmlFor="learner-name">What should we call you?</label>
      </h1>
      <input
        id="learner-name"
        type="text"
        // oxlint-disable-next-line jsx-a11y/autocomplete-valid -- "given-name" is a valid token (HTML autofill)
        autoComplete="given-name"
        aria-describedby="learner-name-hint"
        autoFocus
        value={draft}
        onChange={(e) => setDraft(graphemes(e.target.value).slice(0, NAME_MAX).join(''))}
        className={cn(field, 'mt-8 w-80')}
      />
      <p id="learner-name-hint" className="mt-3 text-[13px] text-muted">
        Shared with Wall Street Prep with your practice, to follow your progress. You can change it
        here on the welcome screen next time.
      </p>
      <Actions back={back}>
        <button type="submit" disabled={!cleanName(draft)} className={cn(primaryButton, big)}>
          Continue
        </button>
        {other}
      </Actions>
    </Form>
  )
}

// The role, the same setting as the "Preparing for" picker: choosing one sets it.
function RoleStep({ back, onNext }: { back: ReactNode; onNext: () => void }) {
  const role = useRole()
  // Continuing keeps the role shown, even the default
  const next = () => {
    setRole(role)
    onNext()
  }
  return (
    // Enter on a choice goes on, as in a text field (Form)
    <Form onSubmit={next}>
      <h1 id="role-question" className={question}>
        What are you preparing for?
      </h1>
      <p className={cn(subline, 'mt-4')}>
        It shapes your question list and your level. You can change it any time.
      </p>
      <div role="radiogroup" aria-labelledby="role-question" className="mt-6 grid gap-1.5 sm:mt-8">
        {ROLES.map((r) => (
          <label
            key={r}
            className={cn(
              'flex min-h-11 cursor-pointer items-center justify-between gap-3 rounded-lg border px-4 text-[15px] transition-colors has-[:focus-visible]:outline-2 has-[:focus-visible]:outline-offset-3 has-[:focus-visible]:outline-focus motion-reduce:transition-none',
              r === role
                ? 'border-brand bg-brand-soft font-medium text-brand'
                : 'border-card-border bg-surface text-ink hover:bg-row',
            )}
          >
            <input
              type="radio"
              name="role"
              value={r}
              aria-label={r}
              checked={r === role}
              autoFocus={r === role}
              onChange={() => setRole(r)}
              className="sr-only"
            />
            {/* The radio carries the name; this is what the eye reads */}
            <span aria-hidden="true">{r}</span>
          </label>
        ))}
      </div>
      <Actions back={back}>
        <button type="submit" className={cn(primaryButton, big)}>
          Continue
        </button>
      </Actions>
    </Form>
  )
}

// The interview date, the same one Home counts down to (lib/goals), saved the same way (so a
// study plan is rebuilt for it); optional, and Not sure yet clears it.
function DateStep({ back, onNext }: { back: ReactNode; onNext: () => void }) {
  const goals = useGoals()
  const role = useRole()
  const progress = useProgress()
  const [date, setDate] = useState(goals.interviewDate ?? '')
  const [today] = useState(() =>
    new Date(Date.now() - new Date().getTimezoneOffset() * 60_000).toISOString().slice(0, 10),
  )
  // As saveGoals: a new date rebuilds the plan. The plan module loads only then, so the welcome
  // screen doesn't ship the question data it reads.
  const save = (interviewDate: string | null) => {
    const next = { ...goals, interviewDate }
    setGoals(next)
    if (interviewDate !== goals.interviewDate)
      void import('@/data/plan').then((m) => m.replan(role, next, progress))
    onNext()
  }
  return (
    <Form
      onSubmit={() => {
        if (date) save(date)
      }}
    >
      <h1 className={question}>
        <label htmlFor="interview-date">When is your interview?</label>
      </h1>
      <p id="interview-date-hint" className={cn(subline, 'mt-4')}>
        Home counts down to it, and the placement test plans your weeks around it.
      </p>
      <input
        id="interview-date"
        type="date"
        min={today}
        aria-describedby="interview-date-hint"
        autoFocus
        value={date}
        onChange={(e) => setDate(e.target.value)}
        className={cn(field, 'mt-8 w-60')}
      />
      <Actions back={back}>
        <button type="submit" disabled={!date} className={cn(primaryButton, big)}>
          Continue
        </button>
        <button type="button" onClick={() => save(null)} className={small}>
          Not sure yet
        </button>
      </Actions>
    </Form>
  )
}

function Done({ name, back, onEnter }: { name: string; back: ReactNode; onEnter: () => void }) {
  const role = useRole()
  const { interviewDate } = useGoals()
  const [thisYear] = useState(() => new Date().getFullYear())
  const day = interviewDate ? new Date(`${interviewDate}T00:00`) : null
  // The year shows when it isn't this year's
  const when = day?.toLocaleDateString('en-US', {
    weekday: 'short',
    month: 'short',
    day: 'numeric',
    year: day.getFullYear() === thisYear ? undefined : 'numeric',
  })
  return (
    <>
      <Greeting lead="You’re set" name={name} />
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
          Go to Home
          <ArrowRight className="size-4" strokeWidth={2} />
        </button>
      </Actions>
    </>
  )
}

// Every later landing: a welcome back, by name if there is one, with the role it's set up for, over
// the log-in. The role and name can be changed here. Someone who never picked a role is asked for
// it first.
function Return({ onEnter }: { onEnter: () => void }) {
  const { name } = useLearner()
  const role = useRole()
  const [view, setView] = useState<'greet' | 'role' | 'name'>(() =>
    roleChosen() ? 'greet' : 'role',
  )
  // The button that opened a change, so focus goes back to it; none on arrival.
  const [from, setFrom] = useState<'role' | 'name' | null>(null)
  const ref = useStepIn(view, view === 'greet' ? -1 : 1)
  const changeRole = useRef<HTMLButtonElement>(null)
  const changeName = useRef<HTMLButtonElement>(null)
  const open = (next: 'role' | 'name') => {
    setFrom(next)
    setView(next)
  }
  const back = () => setView('greet')
  useEffect(() => {
    if (view !== 'greet') return
    // On arrival the email field takes focus (LogInForm); back from a change, its button does.
    if (from === 'role') changeRole.current?.focus()
    else if (from === 'name') changeName.current?.focus()
  }, [view, from])
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.defaultPrevented || e.isComposing) return
      // Escape cancels a change made from here; the first role question can't be skipped.
      if (e.key !== 'Escape' || view === 'greet' || (view === 'role' && !from)) return
      e.preventDefault()
      back()
    }
    document.addEventListener('keydown', onKeyDown)
    return () => document.removeEventListener('keydown', onKeyDown)
  })
  return (
    <Screen center={view === 'greet'}>
      <div ref={ref} key={view}>
        {view === 'role' ? (
          <RoleStep back={null} onNext={back} />
        ) : view === 'name' ? (
          <NameForm
            initial={name}
            onSave={(n) => {
              setLearner({ name: n, declined: false })
              onEnter()
            }}
            other={
              <button type="button" onClick={back} className={small}>
                Cancel
              </button>
            }
          />
        ) : (
          <>
            <Greeting lead="Welcome back" name={name} />
            <p className={cn(subline, 'mt-6')}>
              {/* The role in the brand color, as it shows when chosen */}
              Preparing for <span className="font-medium text-brand">{role}</span>.
            </p>
            <LogInForm onLogIn={onEnter} />
            {/* Outlined, so they read as buttons; together when a narrow screen wraps them */}
            <div className="mt-6 flex flex-wrap gap-2 sm:gap-3">
              <button
                ref={changeRole}
                type="button"
                onClick={() => open('role')}
                className={change}
              >
                Change role
              </button>
              <button
                ref={changeName}
                type="button"
                onClick={() => open('name')}
                className={change}
              >
                {name ? 'Change name' : 'Add your name'}
              </button>
            </div>
          </>
        )}
      </div>
    </Screen>
  )
}
