import { ArrowRight, Check, X } from 'lucide-react'
import { useEffect, useMemo, useRef, useState } from 'react'
import { Skeleton } from '@/components/shared/Skeleton'
import { primaryButton, quietButton, secondaryButton } from '@/components/shared/buttons'
import type { Role } from '@/data/curriculum'
import { dayNumber, orderUpFor } from '@/data/games'
import { recordGame, useProgress } from '@/data/progress'
import type { Question } from '@/data/questionMeta'
import { navigate } from '@/lib/router'
import { cn } from '@/lib/utils'
import { BackToWeek, Finished, GameHeading } from './gameParts'
import { drillUrl, resultLine } from './gameText'

// Order Up: three interview questions a day. Tap each answer framework's steps, shown without the
// words that give the order away, into the order you'd say them, then Check. A step goes to the
// next empty place; Undo takes the last one back. The frameworks sit with the answers, which load
// apart from the question index, so they're fetched when the game opens.
export function OrderUp({ role, day, onBack }: { role: Role; day: string; onBack: () => void }) {
  const [questions, setQuestions] = useState<readonly Question[] | null>(null)
  const [failed, setFailed] = useState(0)
  useEffect(() => {
    let live = true
    import('@/data/questions').then(
      (m) => live && setQuestions(Object.values(m.TOPIC_QUESTIONS).flat()),
      () => live && setFailed((n) => n + 1),
    )
    return () => {
      live = false
    }
  }, [])
  return (
    <div className="enter-fade max-w-[640px]">
      <BackToWeek onBack={onBack} />
      <GameHeading title="Order Up" day={day} />
      {questions ? (
        <Rounds role={role} day={day} questions={questions} onBack={onBack} />
      ) : failed ? (
        <p role="alert" className="mt-4 text-[13px] text-ink">
          Today’s questions didn’t load. Check your connection and{' '}
          <button
            type="button"
            className="font-medium underline"
            onClick={() => window.location.reload()}
          >
            reload
          </button>
          .
        </p>
      ) : (
        <Skeleton
          label="Loading today’s questions"
          className="mt-4 space-y-2"
          bars={['h-5 w-3/4', 'h-11', 'h-11', 'h-11']}
        />
      )}
    </div>
  )
}

function Rounds({
  role,
  day,
  questions,
  onBack,
}: {
  role: Role
  day: string
  questions: readonly Question[]
  onBack: () => void
}) {
  const played = useProgress().games[`order-up:${day}`]
  const rounds = useMemo(() => orderUpFor(role, dayNumber(day), questions), [role, day, questions])
  const [round, setRound] = useState(0)
  // The places filled so far, as indexes into the round's shuffled steps
  const [placed, setPlaced] = useState<number[]>([])
  const [checked, setChecked] = useState(false)
  const [mistakes, setMistakes] = useState(0)
  const [perfect, setPerfect] = useState(0)
  const done = !!played || round >= rounds.length
  const box = useRef<HTMLDivElement>(null)
  const result = useRef<HTMLDivElement>(null)
  // Finishing a run puts focus on the answers (the Next button it was on is gone)
  useEffect(() => {
    if (done && round > 0) result.current?.focus()
  }, [done, round])
  // Where focus goes after the next change: a placed step leaves the list, so the keyboard
  // lands on the next one (or Check); Check hands it to Next.
  const focus = useRef<'steps' | 'undo' | 'next' | null>(null)
  useEffect(() => {
    const to = focus.current
    focus.current = null
    if (!to) return
    const first = (sel: string) => box.current?.querySelector<HTMLElement>(sel)
    if (to === 'next') first('[data-next]')?.focus()
    else if (to === 'undo') (first('[data-undo]:not(:disabled)') ?? first('[data-step]'))?.focus()
    else (first('[data-step]') ?? first('[data-check]'))?.focus()
  }, [placed, checked])

  if (!rounds.length)
    return <p className="mt-4 text-[13px] text-ink">There are no questions to order yet.</p>

  if (done)
    return (
      <div ref={result} tabIndex={-1} className="outline-none">
        <p className="mt-4 text-[13px] text-card-body">Today’s answers, in the right order.</p>
        <div className="mt-4 space-y-6">
          {rounds.map((r) => (
            <section key={r.question.id} aria-label={r.question.number}>
              <p className="text-[14px] leading-snug font-medium text-ink-strong">
                “{r.question.q}”
              </p>
              <ol className="mt-2 space-y-1.5 text-[13px] leading-snug text-ink">
                {r.steps.map((s, i) => (
                  <li key={i} className="flex gap-2">
                    <span className="w-4 shrink-0 font-semibold text-muted">{i + 1}.</span>
                    {s}
                  </li>
                ))}
              </ol>
              <button
                type="button"
                onClick={() => navigate(drillUrl(r.question.number))}
                className={cn(quietButton, 'mt-1 -ml-2.5 font-medium text-ink-strong')}
              >
                Drill this question
                <ArrowRight className="size-3.5" strokeWidth={2} aria-hidden="true" />
              </button>
            </section>
          ))}
        </div>
        <Finished
          line={
            played
              ? resultLine('order-up', played)
              : `${perfect} of ${rounds.length} in order on the first try`
          }
          onBack={onBack}
        />
      </div>
    )

  const r = rounds[round]
  const left = r.shuffled.map((_, i) => i).filter((i) => !placed.includes(i))
  const wrong = (slot: number) => r.shuffled[placed[slot]] !== r.steps[slot]
  const place = (i: number) => {
    focus.current = 'steps'
    setPlaced((p) => [...p, i])
  }
  const check = () => {
    const off = placed.filter((_, slot) => wrong(slot)).length
    setMistakes((m) => m + off)
    if (!off) setPerfect((p) => p + 1)
    focus.current = 'next'
    setChecked(true)
  }
  const next = () => {
    if (round + 1 >= rounds.length)
      recordGame('order-up', day, { solved: perfect === rounds.length, mistakes })
    focus.current = 'steps'
    setRound((x) => x + 1)
    setPlaced([])
    setChecked(false)
  }
  const last = round + 1 >= rounds.length
  const off = placed.filter((_, slot) => wrong(slot)).length
  return (
    <div ref={box}>
      <p className="mt-4 text-[13px] text-card-body">
        Question {round + 1} of {rounds.length}. Tap the steps in the order you’d say them.
      </p>
      <p className="mt-3 text-[15px] leading-snug font-medium text-ink-strong">“{r.question.q}”</p>
      <ol aria-label="Your order" className="mt-4 space-y-2">
        {r.steps.map((correct, slot) => {
          const step = placed[slot] === undefined ? undefined : r.shuffled[placed[slot]]
          const bad = checked && wrong(slot)
          return (
            <li key={slot} className="flex items-start gap-3">
              <span className="mt-2.5 w-4 shrink-0 text-center text-[12px] font-semibold text-muted">
                {slot + 1}
              </span>
              <div
                className={cn(
                  'min-h-11 flex-1 rounded-lg border px-3 py-2.5 text-[13px] leading-snug',
                  step === undefined
                    ? 'border-dashed border-card-border-hover'
                    : !checked
                      ? 'border-ink-strong bg-surface text-ink-strong'
                      : bad
                        ? 'border-level-hard bg-level-hard/10 text-ink-strong'
                        : 'border-level-easy bg-level-easy/10 text-ink-strong',
                )}
              >
                {step !== undefined && (
                  <span className="flex items-start gap-2">
                    {checked &&
                      (bad ? (
                        <X
                          aria-hidden="true"
                          className="mt-px size-4 shrink-0 text-level-hard"
                          strokeWidth={2.5}
                        />
                      ) : (
                        <Check
                          aria-hidden="true"
                          className="mt-px size-4 shrink-0 text-level-easy"
                          strokeWidth={2.5}
                        />
                      ))}
                    <span>
                      {checked && (
                        <span className="sr-only">{bad ? 'Wrong place: ' : 'Right place: '}</span>
                      )}
                      {step}
                      {bad && (
                        <span className="mt-1 block text-card-body">Should be: {correct}</span>
                      )}
                    </span>
                  </span>
                )}
              </div>
            </li>
          )
        })}
      </ol>

      {checked ? (
        <>
          <p role="status" className="mt-4 text-[13px] font-medium text-ink-strong">
            {off ? `${off} of ${r.steps.length} steps out of place.` : 'All in order.'}
          </p>
          <div className="mt-3">
            <button type="button" data-next onClick={next} className={primaryButton}>
              {last ? 'See Results' : 'Next Question'}
            </button>
          </div>
        </>
      ) : (
        <>
          {left.length > 0 && (
            <div role="group" aria-label="Steps to place" className="mt-4 space-y-2">
              {left.map((i) => (
                <button
                  key={i}
                  type="button"
                  data-step
                  onClick={() => place(i)}
                  className="block min-h-11 w-full rounded-lg border border-card-border-hover bg-surface px-3 py-2.5 text-left text-[13px] leading-snug text-ink-strong transition-colors hover:bg-row"
                >
                  {r.shuffled[i]}
                </button>
              ))}
            </div>
          )}
          <div className="mt-4 flex flex-wrap gap-2">
            <button
              type="button"
              data-undo
              disabled={!placed.length}
              onClick={() => {
                focus.current = 'undo'
                setPlaced((p) => p.slice(0, -1))
              }}
              className={secondaryButton}
            >
              Undo
            </button>
            <button
              type="button"
              data-check
              disabled={left.length > 0}
              onClick={check}
              className={primaryButton}
            >
              Check
            </button>
          </div>
        </>
      )}
    </div>
  )
}
