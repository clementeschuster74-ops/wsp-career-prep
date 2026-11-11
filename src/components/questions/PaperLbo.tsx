import { CircleAlert, CircleCheck } from 'lucide-react'
import { useEffect, useId, useRef, useState, type FormEvent, type ReactNode, type Ref } from 'react'
import {
  LBO_CASES,
  LBO_KEY,
  LBO_LEVELS,
  calculateLbo,
  caseFor,
  gradeLbo,
  lboSensitivity,
  levelOf,
  newDraft,
  nextCaseId,
  parseDraft,
  parseEstimate,
  readDraft,
  saveDraft,
  type LboCase,
  type LboDraft,
  type LboLevel,
  type LboResult,
} from '@/lib/paperLbo'
import { brandButton, secondaryButton } from '@/components/shared/buttons'
import { useSegmentFade } from '@/components/shared/segmented'
import { useIndicator } from '@/lib/motion'
import { cn } from '@/lib/utils'

const fixed = (n: number, digits: number) =>
  n.toLocaleString('en-US', { minimumFractionDigits: digits, maximumFractionDigits: digits })
const money = (n: number) => `$${n.toLocaleString('en-US', { maximumFractionDigits: 2 })}m`
const multiple = (n: number) => `${fixed(n, 1)}×`
const moicText = (n: number) => `${fixed(n, 2)}×`
const pct = (n: number, digits = 0) => `${fixed(n, digits)}%`
const clock = (s: number) =>
  `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`

type Timer = { status: 'idle' | 'running' | 'paused' | 'stopped'; ms: number; since: number | null }
const IDLE: Timer = { status: 'idle', ms: 0, since: null }
const elapsed = (t: Timer, now: number) =>
  t.ms + (t.since === null ? 0 : Math.max(0, now - t.since))
const halt = (t: Timer, status: 'paused' | 'stopped'): Timer =>
  t.status === 'idle' ? t : { status, ms: elapsed(t, performance.now()), since: null }

const card = 'rounded-card border border-card-border bg-surface'
const action = 'min-h-11 rounded-lg px-5 text-[14px]'

// The Paper LBO, Questions' last tab: a fictional buyout to work in your head. One wide card: the
// title with New case and an optional timer, the difficulty, the case as a tinted brief, the two estimates as
// figure-sized fields, then the solution (returns first, the grade, the workings, a sensitivity
// grid). The case is saved on this device as it changes, and follows saves from other tabs.
export function PaperLbo() {
  const id = useId()
  const [draft, setDraft] = useState(readDraft)
  const [saveFailed, setSaveFailed] = useState(false)
  const [errors, setErrors] = useState({ moic: false, irr: false })
  // The level a new case is waiting to replace the typed estimates with, while that is confirmed.
  const [confirming, setConfirming] = useState<LboLevel | null>(null)
  const [timer, setTimer] = useState<Timer>(IDLE)
  const [now, setNow] = useState(0)
  const moicRef = useRef<HTMLInputElement>(null)
  const irrRef = useRef<HTMLInputElement>(null)
  const resultRef = useRef<HTMLDivElement>(null)
  const askedFrom = useRef<HTMLElement | null>(null)
  const keepRef = useRef<HTMLButtonElement>(null)

  const update = (next: LboDraft) => {
    setDraft(next)
    setSaveFailed(!saveDraft(next))
  }

  // Another tab's save replaces this one's case, so the two never disagree.
  useEffect(() => {
    const sync = (e: StorageEvent) => {
      if (e.key === LBO_KEY || e.key === null) setDraft(parseDraft(e.newValue) ?? newDraft())
    }
    window.addEventListener('storage', sync)
    return () => window.removeEventListener('storage', sync)
  }, [])

  // The timer ticks while running and pauses when the window loses focus or is hidden.
  useEffect(() => {
    if (timer.status !== 'running') return
    const pause = () => setTimer((t) => halt(t, 'paused'))
    const hidden = () => document.hidden && pause()
    const tick = window.setInterval(() => setNow(performance.now()), 250)
    window.addEventListener('blur', pause)
    document.addEventListener('visibilitychange', hidden)
    return () => {
      window.clearInterval(tick)
      window.removeEventListener('blur', pause)
      document.removeEventListener('visibilitychange', hidden)
    }
  }, [timer.status])

  useEffect(() => {
    if (confirming) keepRef.current?.focus()
  }, [confirming])

  const c = caseFor(draft.caseId) ?? LBO_CASES[0]
  const level = levelOf(c.id)
  const pill = useIndicator<HTMLDivElement>(level)
  const result = calculateLbo(c)!
  const solved = draft.status !== 'draft'
  const moic = parseEstimate(draft.moicInput, 'moic')
  const irr = parseEstimate(draft.irrInput, 'irr')
  const grade =
    draft.status === 'checked' && moic !== null && irr !== null ? gradeLbo(result, moic, irr) : null
  const seconds = Math.floor(elapsed(timer, now) / 1000)

  const estimate = (kind: 'moic' | 'irr', value: string) => {
    update({ ...draft, [kind === 'moic' ? 'moicInput' : 'irrInput']: value.slice(0, 80) })
    setErrors((e) => ({ ...e, [kind]: false }))
  }
  const nextCase = (to = level) => {
    update(newDraft(nextCaseId(to, to === level ? c.id : undefined)))
    setErrors({ moic: false, irr: false })
    setConfirming(null)
    setTimer(IDLE)
    setNow(0)
    requestAnimationFrame(() => moicRef.current?.focus())
  }
  // Typed estimates are only replaced once confirmed.
  const askNextCase = (to: LboLevel, from: HTMLElement) => {
    if (solved || !(draft.moicInput.trim() || draft.irrInput.trim())) return nextCase(to)
    askedFrom.current = from
    setConfirming(to)
  }
  const finish = (status: 'checked' | 'revealed') => {
    setTimer((t) => halt(t, 'stopped'))
    setConfirming(null)
    update({ ...draft, status })
    requestAnimationFrame(() => resultRef.current?.focus({ preventScroll: true }))
  }
  const check = (e: FormEvent) => {
    e.preventDefault()
    const next = { moic: moic === null, irr: irr === null }
    setErrors(next)
    if (next.moic || next.irr) return (next.moic ? moicRef : irrRef).current?.focus()
    finish('checked')
  }

  return (
    <section
      aria-labelledby={`${id}-title`}
      className={cn(
        card,
        'paper-lbo mx-auto max-w-[960px] px-9 pt-6 pb-6 max-sm:px-5 max-sm:pt-5 max-sm:pb-6',
      )}
    >
      <header className="flex flex-wrap items-center gap-x-2 gap-y-3">
        <h2
          id={`${id}-title`}
          className="mr-auto text-[28px] leading-[34px] font-semibold tracking-[-0.025em] text-ink-strong max-sm:text-[24px]"
        >
          Paper LBO
        </h2>
        {timer.status !== 'idle' && (
          <span className="flex items-baseline gap-2 text-[14px] text-muted">
            Practice time
            <time
              role="timer"
              aria-live="off"
              dateTime={`PT${seconds}S`}
              className="text-[15px] font-semibold text-ink-strong tabular-nums"
            >
              {clock(seconds)}
            </time>
            {timer.status === 'running'
              ? 'Running'
              : timer.status === 'paused'
                ? 'Paused'
                : 'Stopped'}
          </span>
        )}
        {!solved && (
          <>
            <button
              type="button"
              onClick={(e) => askNextCase(level, e.currentTarget)}
              className={cn(secondaryButton, action)}
            >
              New case
            </button>
            <button
              type="button"
              aria-describedby={`${id}-timer`}
              onClick={() => {
                const t = performance.now()
                setNow(t)
                setTimer((x) =>
                  x.status === 'running'
                    ? halt(x, 'paused')
                    : { ...x, status: 'running', since: t },
                )
              }}
              className={cn(secondaryButton, action)}
            >
              {timer.status === 'running'
                ? 'Pause timer'
                : timer.status === 'paused'
                  ? 'Resume timer'
                  : 'Start timer'}
            </button>
            <span id={`${id}-timer`} className="sr-only">
              Optional. It resets when you leave and pauses when this window is in the background.
            </span>
          </>
        )}
      </header>

      <div className="mt-4 flex flex-wrap items-center gap-x-4 gap-y-2.5">
        <div
          ref={pill}
          role="group"
          aria-label="Difficulty"
          aria-describedby={`${id}-level-about`}
          className="coach-switch lbo-levels slide-indicator"
        >
          {LBO_LEVELS.map((l) => (
            <button
              key={l.id}
              type="button"
              aria-pressed={l.id === level}
              onClick={(e) => l.id !== level && askNextCase(l.id, e.currentTarget)}
            >
              {l.label}
            </button>
          ))}
        </div>
        <p id={`${id}-level-about`} className="sr-only">
          {LBO_LEVELS.find((l) => l.id === level)!.blurb}
        </p>
      </div>

      {saveFailed && (
        <p
          role="alert"
          className="enter-fade mt-4 rounded-lg border border-card-border px-4 py-3 text-[14px] text-card-body"
        >
          This case couldn’t be saved on this device. Your work stays here until you leave.
        </p>
      )}
      {confirming && (
        <div
          role="group"
          aria-labelledby={`${id}-confirm`}
          className="mt-4 flex flex-wrap items-center gap-3 rounded-lg border border-card-border px-4 py-3"
        >
          <p id={`${id}-confirm`} className="mr-auto text-[14px] text-card-body">
            Replace your estimates with a new{' '}
            {confirming === level ? '' : `${LBO_LEVELS.find((l) => l.id === confirming)!.label} `}
            case?
          </p>
          <button
            ref={keepRef}
            type="button"
            onClick={() => (setConfirming(null), askedFrom.current?.focus())}
            className={cn(secondaryButton, action)}
          >
            Keep working
          </button>
          <button
            type="button"
            onClick={() => nextCase(confirming)}
            className={cn(secondaryButton, action)}
          >
            Replace
          </button>
        </div>
      )}

      <p className="mt-4 rounded-lg bg-page px-5 py-4 text-[18px] leading-[1.55] text-pretty text-card-body max-sm:p-4 max-sm:text-[16px] [&_strong]:font-semibold [&_strong]:text-ink-strong [&_strong]:tabular-nums">
        Buy a business with <strong>{money(c.ebitda)} EBITDA</strong> at{' '}
        <strong>{multiple(c.entryMultiple)} EBITDA</strong>. Debt funds{' '}
        <strong>{pct(c.debtPercent)} of entry EV</strong>.
        {!!c.feePercent && (
          <>
            {' '}
            Fees of <strong>{pct(c.feePercent, c.feePercent % 1 ? 1 : 0)} of entry EV</strong> are
            paid with equity.
          </>
        )}{' '}
        Exit after <strong>{c.years} years</strong> at{' '}
        <strong>{multiple(c.exitMultiple)} EBITDA</strong>, having repaid{' '}
        <strong>{pct(c.repaymentPercent)} of initial debt</strong>.{' '}
        {c.growthPercent ? (
          <>
            EBITDA grows <strong>{pct(c.growthPercent)} a year</strong>.
          </>
        ) : (
          'EBITDA stays flat.'
        )}
      </p>

      {!solved && (
        <form noValidate onSubmit={check} className="mt-5">
          <div className="grid gap-x-6 gap-y-4 sm:grid-cols-2">
            <Estimate
              id={`${id}-moic`}
              ref={moicRef}
              label="Estimated MOIC"
              unit="×"
              value={draft.moicInput}
              error={errors.moic && 'Enter a MOIC of 0 or more, like 2.5.'}
              onChange={(v) => estimate('moic', v)}
            />
            <Estimate
              id={`${id}-irr`}
              ref={irrRef}
              label="Estimated IRR"
              unit="%"
              // A text keypad: iPhone's decimal one has no minus for a negative IRR
              inputMode="text"
              value={draft.irrInput}
              error={errors.irr && 'Enter an IRR of −100 or more, like 15.'}
              onChange={(v) => estimate('irr', v)}
            />
          </div>
          <details className="fold mt-4 border-y border-card-border">
            <summary className="flex min-h-11 cursor-pointer items-center text-[14px] font-semibold text-ink-strong">
              Assumptions &amp; scoring
            </summary>
            <div className="space-y-3 pb-4 text-[14px] text-muted">
              <p>{assumptions(c)}</p>
              <p>
                Shortcuts: 2× in 3 years ≈ 26% a year, 2× in 5 ≈ 15%, 2.5× in 5 ≈ 20%, 3× in 5 ≈
                25%.
                {!!c.growthPercent && ' Growth over 5 years: 5% ≈ 1.28×, 8% ≈ 1.47×, 10% ≈ 1.61×.'}
              </p>
              <p>Within range means ±0.10× MOIC and ±1 percentage point IRR.</p>
            </div>
          </details>
          <div className="mt-4 flex flex-wrap gap-2.5 max-sm:[&>*]:flex-1">
            <button type="submit" className={cn(brandButton, action)}>
              Check answer
            </button>
            <button
              type="button"
              onClick={() => finish('revealed')}
              className={cn(secondaryButton, action)}
            >
              Show solution
            </button>
          </div>
        </form>
      )}

      {solved && (
        <div
          ref={resultRef}
          tabIndex={-1}
          aria-labelledby={`${id}-solution`}
          role="region"
          className="enter-rise mt-8 border-t border-card-border pt-7 outline-none"
        >
          <h3 id={`${id}-solution`} className="question-card-label">
            Solution
            {draft.status === 'revealed' && (
              <span className="font-normal"> · viewed, unscored</span>
            )}
          </h3>
          <dl className="mt-3 grid grid-cols-2 gap-6">
            <Figure label="MOIC" value={moicText(result.moic)} />
            <Figure label="Annual IRR" value={pct(result.irrPercent, 2)} />
          </dl>
          {draft.status === 'checked' &&
            (grade ? (
              <ul
                role="status"
                aria-label="Your estimates"
                className="mt-5 grid gap-3 sm:grid-cols-2"
              >
                <Grade
                  ok={grade.moic}
                  label={`Your MOIC: ${moicText(moic!)}`}
                  review="Review the equity calculation."
                />
                <Grade
                  ok={grade.irr}
                  label={`Your IRR: ${pct(irr!, 2)}`}
                  review="Review the annual return."
                />
              </ul>
            ) : (
              <p role="alert" className="mt-5 text-[14px] text-card-body">
                The saved estimates couldn’t be read, so this solution is unscored.
              </p>
            ))}
          <Disclosure title="Show calculations">
            <div className="grid gap-x-8 gap-y-6 sm:grid-cols-2">
              <Workings
                title="Entry capital structure"
                rows={[
                  [
                    'Entry enterprise value',
                    `${money(c.ebitda)} × ${multiple(c.entryMultiple)}`,
                    result.entryEV,
                  ],
                  [
                    'Initial debt',
                    `${money(result.entryEV)} × ${pct(c.debtPercent)}`,
                    result.initialDebt,
                  ],
                  ...(c.feePercent
                    ? [
                        [
                          'Transaction fees',
                          `${money(result.entryEV)} × ${pct(c.feePercent, c.feePercent % 1 ? 1 : 0)}`,
                          result.fees,
                        ] as Row,
                      ]
                    : []),
                  [
                    'Sponsor equity invested',
                    c.feePercent
                      ? `${money(result.entryEV)} + ${money(result.fees)} − ${money(result.initialDebt)}`
                      : `${money(result.entryEV)} − ${money(result.initialDebt)}`,
                    result.entryEquity,
                  ],
                ]}
              />
              <Workings
                title="Exit and returns"
                rows={[
                  [
                    'Debt repaid',
                    `${money(result.initialDebt)} × ${pct(c.repaymentPercent)}`,
                    result.debtRepaid,
                  ],
                  [
                    'Remaining debt',
                    `${money(result.initialDebt)} − ${money(result.debtRepaid)}`,
                    result.exitDebt,
                  ],
                  ...(c.growthPercent
                    ? [
                        [
                          'Exit EBITDA',
                          `${money(c.ebitda)} × ${fixed(1 + c.growthPercent / 100, 2)}^${c.years}`,
                          result.exitEbitda,
                        ] as Row,
                      ]
                    : []),
                  [
                    'Exit enterprise value',
                    `${money(result.exitEbitda)} × ${multiple(c.exitMultiple)}`,
                    result.exitEV,
                  ],
                  [
                    'Sponsor equity at exit',
                    `${money(result.exitEV)} − ${money(result.exitDebt)}`,
                    result.exitEquity,
                  ],
                ]}
                note="Debt repayment reduces exit debt; it is not added again as cash."
              />
            </div>
            <div className="mt-6 space-y-2 text-[14px] text-card-body">
              <p>
                MOIC:{' '}
                <strong className="text-ink-strong tabular-nums">{moicText(result.moic)}</strong>
                <span className="ml-3 text-muted tabular-nums">
                  {money(result.exitEquity)} ÷ {money(result.entryEquity)}
                </span>
              </p>
              <p>
                Annual IRR:{' '}
                <strong className="text-ink-strong tabular-nums">
                  {pct(result.irrPercent, 2)}
                </strong>
                <span className="ml-3 text-muted tabular-nums">
                  [({result.moic.toLocaleString('en-US', { maximumFractionDigits: 4 })})
                  <sup>1/{c.years}</sup> − 1] × 100%
                </span>
              </p>
              <p className="text-muted">{assumptions(c)}</p>
            </div>
          </Disclosure>
          <Sensitivity key={c.id} c={c} />
          <div className="mt-7 flex">
            <button
              type="button"
              onClick={() => nextCase()}
              className={cn(brandButton, action, 'max-sm:flex-1')}
            >
              Next case
            </button>
          </div>
        </div>
      )}
    </section>
  )
}

// What the case leaves out, so a student knows not to look for it.
const assumptions = (c: LboCase) =>
  c.growthPercent
    ? 'Repayment is cumulative and EBITDA compounds once a year. Fees add to the equity invested and earn nothing. No extra cash at exit or interim distributions.'
    : 'Repayment is cumulative. No extra cash at exit, transaction fees, or interim distributions.'

function Estimate({
  ref,
  ...p
}: {
  ref: Ref<HTMLInputElement>
  id: string
  label: string
  unit: string
  inputMode?: 'decimal' | 'text'
  value: string
  error: string | false
  onChange: (value: string) => void
}) {
  return (
    <div>
      <label htmlFor={p.id} className="mb-1.5 block text-[14px] font-medium text-ink-strong">
        {p.label}
      </label>
      <div className="relative">
        <input
          ref={ref}
          id={p.id}
          type="text"
          inputMode={p.inputMode ?? 'decimal'}
          autoComplete="off"
          maxLength={80}
          value={p.value}
          aria-invalid={!!p.error || undefined}
          aria-describedby={p.error ? `${p.id}-error` : undefined}
          onChange={(e) => p.onChange(e.currentTarget.value)}
          className="block h-14 w-full min-w-0 rounded-lg border border-control-border bg-surface pr-16 pl-[18px] text-[24px] font-semibold tracking-[-0.01em] text-ink-strong tabular-nums transition-[border-color,box-shadow] hover:border-card-border-hover focus:border-focus focus:shadow-[0_0_0_3px_color-mix(in_srgb,var(--color-focus)_22%,transparent)] focus:outline-none aria-invalid:border-weak motion-reduce:transition-none max-[380px]:text-[20px]"
        />
        {/* A divided suffix slot, so × reads as the multiple's unit and not as a clear button */}
        <span
          aria-hidden="true"
          className="pointer-events-none absolute inset-y-3 right-0 flex w-13 items-center justify-center border-l border-card-border text-[18px] font-medium text-muted"
        >
          {p.unit}
        </span>
      </div>
      {p.error && (
        <p id={`${p.id}-error`} className="mt-2 text-[14px] text-weak">
          {p.error}
        </p>
      )}
    </div>
  )
}

function Figure({ label, value }: { label: string; value: string }) {
  return (
    <div>
      <dt className="text-[14px] text-muted">{label}</dt>
      <dd className="text-[44px] leading-[52px] font-semibold tracking-[-0.03em] text-ink-strong tabular-nums max-sm:text-[34px] max-sm:leading-10">
        {value}
      </dd>
    </div>
  )
}

function Grade({ ok, label, review }: { ok: boolean; label: string; review: string }) {
  return (
    <li className="flex gap-2.5 rounded-lg border border-card-border bg-page px-3.5 py-2.5 text-[14px]">
      {ok ? (
        <CircleCheck
          aria-hidden="true"
          className="mt-0.5 size-4 shrink-0 text-progress"
          strokeWidth={2}
        />
      ) : (
        <CircleAlert
          aria-hidden="true"
          className="mt-0.5 size-4 shrink-0 text-weak"
          strokeWidth={2}
        />
      )}
      <span className="min-w-0">
        <span className="block text-muted tabular-nums">{label}</span>
        <span className="font-semibold text-ink-strong">{ok ? 'Within range' : review}</span>
      </span>
    </li>
  )
}

function Disclosure({ title, children }: { title: string; children: ReactNode }) {
  return (
    <details className="fold mt-6 border-t border-card-border">
      <summary className="flex min-h-12 cursor-pointer items-center text-[14px] font-semibold text-ink-strong">
        {title}
      </summary>
      <div className="pt-2 pb-2">{children}</div>
    </details>
  )
}

type Row = [name: string, how: string, value: number]

function Workings({ title, rows, note }: { title: string; rows: Row[]; note?: string }) {
  return (
    <section>
      <h4 className="mb-2 text-[14px] font-semibold text-ink-strong">{title}</h4>
      <dl className="text-[14.5px]">
        {rows.map(([name, how, value], i) => (
          <div
            key={name}
            className={cn(
              'flex items-baseline justify-between gap-4 py-2.5',
              i < rows.length - 1 && 'border-b border-card-border',
            )}
          >
            <dt
              className={cn(
                'text-card-body',
                i === rows.length - 1 && 'font-semibold text-ink-strong',
              )}
            >
              {name} <span className="font-normal text-muted tabular-nums">({how})</span>
            </dt>
            <dd className="font-semibold text-ink-strong tabular-nums">{money(value)}</dd>
          </div>
        ))}
      </dl>
      {note && <p className="mt-3 text-[14px] text-muted">{note}</p>}
    </section>
  )
}

// MOIC and IRR as the exit multiple and the debt repaid move around the case; pick a cell to read it.
function Sensitivity({ c }: { c: LboCase }) {
  const { exits, rows } = lboSensitivity(c)
  const [picked, setPicked] = useState<{ exitMultiple: number; repaymentPercent: number } | null>(
    null,
  )
  const cells = rows.flatMap((r) => r.cells)
  const selected = cells.find((x) =>
    picked
      ? x.exitMultiple === picked.exitMultiple && x.repaymentPercent === picked.repaymentPercent
      : x.base,
  )!
  // On a phone the table scrolls sideways, fading at the edge with more rather than cutting it
  const { track, fade } = useSegmentFade(null)
  const reading = (r: LboResult | null) =>
    r ? `${moicText(r.moic)} MOIC · ${pct(r.irrPercent, 2)} Annual IRR` : 'Outside this model'
  return (
    <Disclosure title="See returns sensitivity">
      <p className="text-[14px] text-muted">
        {c.growthPercent
          ? `EBITDA grows ${pct(c.growthPercent)} a year over the ${c.years}-year hold.`
          : `EBITDA stays at ${money(c.ebitda)} over the ${c.years}-year hold.`}{' '}
        Only the exit multiple and debt repayment vary.
      </p>
      <div
        ref={track}
        role="region"
        aria-label="Returns sensitivity"
        tabIndex={0}
        style={fade}
        className="mt-3 overflow-x-auto rounded-lg border border-card-border"
      >
        <table className="w-full min-w-[34rem] border-collapse text-[14px] tabular-nums">
          <caption className="sr-only">
            MOIC and annual IRR by exit multiple and repayment of initial debt
          </caption>
          <thead>
            <tr className="border-b border-card-border">
              <th scope="col" className="p-3 text-left font-semibold text-muted">
                Debt repaid / Exit multiple
              </th>
              {exits.map((m) => (
                <th key={m} scope="col" className="p-3 font-semibold text-ink-strong">
                  {multiple(m)} exit
                  {m === c.exitMultiple && <span className="font-normal text-muted"> (base)</span>}
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.repaymentPercent} className="border-b border-card-border last:border-0">
                <th scope="row" className="p-3 text-left font-semibold text-ink-strong">
                  {pct(r.repaymentPercent)} repaid
                  {r.repaymentPercent === c.repaymentPercent && (
                    <span className="font-normal text-muted"> (base)</span>
                  )}
                </th>
                {r.cells.map((x) => (
                  <td key={x.exitMultiple} className="p-1">
                    <button
                      type="button"
                      disabled={!x.result}
                      aria-pressed={x === selected}
                      aria-label={`Exit ${multiple(x.exitMultiple)}, ${pct(x.repaymentPercent)} repaid: ${reading(x.result)}${x.base ? ', base case' : ''}`}
                      onClick={() => setPicked(x)}
                      className="flex min-h-[72px] w-full flex-col items-center justify-center gap-0.5 rounded-lg px-2 text-muted transition-colors hover:bg-row disabled:opacity-50 aria-pressed:bg-brand-soft aria-pressed:text-ink-strong aria-pressed:shadow-[inset_0_0_0_1.5px_var(--color-brand)]"
                    >
                      {x.result ? (
                        <>
                          <strong className="text-[16px] font-semibold text-ink-strong">
                            {moicText(x.result.moic)}
                          </strong>
                          <span>{pct(x.result.irrPercent, 2)} IRR</span>
                          {x.base && <span className="text-[13px] font-semibold">Base case</span>}
                        </>
                      ) : (
                        'Outside this model'
                      )}
                    </button>
                  </td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <div className="mt-3 flex min-h-11 flex-wrap items-center gap-x-4 gap-y-2 text-[14px] text-card-body">
        <p role="status" aria-live="polite" className="mr-auto">
          {!selected.base && selected.result && (
            <>
              Exit {multiple(selected.exitMultiple)}, {pct(selected.repaymentPercent)} repaid:{' '}
              <strong className="text-ink-strong">{reading(selected.result)}</strong>
            </>
          )}
        </p>
        {!selected.base && (
          <button
            type="button"
            onClick={() => setPicked(null)}
            className={cn(secondaryButton, 'min-h-11 rounded-lg px-4 text-[14px]')}
          >
            Reset to base case
          </button>
        )}
      </div>
    </Disclosure>
  )
}
