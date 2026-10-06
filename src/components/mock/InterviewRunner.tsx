import { ArrowUp, AudioLines, ChevronLeft, Mic, Minus, Plus, X } from 'lucide-react'
import { useEffect, useEffectEvent, useLayoutEffect, useRef, useState } from 'react'
import { outOf10, scoreAnswer, verdictOf } from '@/data/drill'
import {
  INTERVIEWERS,
  nextQuestion,
  nextTarget,
  roundOpening,
  setupLine,
  shapeOf,
  type Difficulty,
  type MockSetup,
  type Target,
} from '@/data/mock'
import { mockById, recordDrill, saveMock, useProgress, type MockInterview } from '@/data/progress'
import { questionByNumber } from '@/data/questions'
import type { Role } from '@/data/curriculum'
import { aiInterviewAnswer, aiInterviewFollowUp, aiInterviewSummary } from '@/lib/interviewAI'
import { speechSupported, useSpeech, useVoice, voiceSupported } from '@/lib/speech'
import { cn } from '@/lib/utils'
import { VoiceView, type VoicePhase } from '../questions/DrillPanel'
import { SetupThread } from './MockCoordinator'

// A mock interview in progress, or its results once it's done. While it runs the screen is just
// the interviewer and the candidate: no scores, hints or answers, and no coaching. Each answer is
// scored quietly (and saved like a drill, so the Report Card sees it); the assessment comes at the
// end. A Superday breaks between rounds, each with a new interviewer.
//
// It always starts in the chat (typing or dictating), and
// the student can switch to voice any time: the interviewer asks out loud, the mic opens, and a
// pause ends the answer, with the words shown in the chat afterward.

export function InterviewRunner({
  id,
  active = true,
  onExit,
  onNew,
}: {
  id: string
  active?: boolean
  onExit: () => void
  onNew: () => void
}) {
  const progress = useProgress()
  const m = progress.mocks[id]
  if (!m) return <p className="pt-12 text-[14px] text-muted">This mock interview isn’t here.</p>
  return m.done ? (
    <Results m={m} onExit={onExit} onNew={onNew} />
  ) : (
    <Running key={m.id} m={m} active={active} onExit={onExit} />
  )
}

function Running({ m, active, onExit }: { m: MockInterview; active: boolean; onExit: () => void }) {
  const activeRef = useRef(active)
  const busyRef = useRef(false)
  const progress = useProgress()
  const lists = { drills: progress.drills, starred: progress.starred }
  const setup = m.setup as MockSetup
  const role = m.role as Role
  const { rounds, perRound } = shapeOf(setup)
  const round = m.rounds.length - 1
  const turns = m.rounds[round].turns
  const answered = m.rounds[round].answers.length
  const between = !m.current && answered >= perRound && round < rounds - 1

  const [draft, setDraft] = useState('')
  const [busy, setBusy] = useState(false)
  const speech = useSpeech()
  const voice = useVoice()
  const transcriptRef = useRef<HTMLElement>(null)
  const inputRef = useRef<HTMLTextAreaElement>(null)
  const canTalk = speechSupported && voiceSupported
  const [view, setView] = useState<'chat' | 'voice'>('chat')
  const [phase, setPhase] = useState<VoicePhase>('speaking')
  const dictating = view === 'chat' && speech.listening

  const lastCoach = [...turns].reverse().find((t) => t.from === 'coach')?.text
  const spoken = useRef<string | null>(null)
  // In voice mode, each new interviewer line is asked out loud, once, and then the mic opens. The
  // chat is silent.
  const sayLine = useEffectEvent((text: string) => {
    if (!activeRef.current || view !== 'voice') return
    setPhase('speaking')
    voice.say(text, () => {
      if (!activeRef.current) return
      setPhase('listening')
      speech.start()
    })
  })
  const hushAll = useEffectEvent(() => {
    voice.hush()
    speech.stop()
  })
  const pauseMode = useEffectEvent(() => {
    if (speech.listening || (view === 'voice' && speech.transcript.trim()))
      setDraft(speech.transcript)
    hushAll()
    speech.setTranscript('')
    setView('chat')
  })
  useLayoutEffect(() => {
    activeRef.current = active
    if (!active) pauseMode()
    return () => {
      activeRef.current = false
    }
  }, [active])
  useEffect(() => {
    if (!lastCoach || spoken.current === lastCoach || between) return
    spoken.current = lastCoach
    sayLine(lastCoach)
  }, [lastCoach, between])
  useEffect(() => {
    const transcript = transcriptRef.current
    if (transcript) transcript.scrollTop = transcript.scrollHeight
  }, [turns.length, busy, view])
  useEffect(() => () => hushAll(), [])

  const save = (next: MockInterview) => saveMock(next)

  // Move on: the next question in this round, a break between rounds, or the end.
  const advance = (next: MockInterview, lastScore: number, closing?: string) => {
    next.target = nextTarget(setup.difficulty as Difficulty, next.target as Target, lastScore)
    next.current = undefined
    const r = next.rounds.length - 1
    const q = nextQuestion(next, role, lists)
    if (q && next.rounds[r].answers.length < perRound) {
      next.current = { number: q.question.number, asked: q.asked, followUp: false }
      next.rounds[r].turns.push({
        from: 'coach',
        text: closing ? `${closing} ${q.asked}` : q.asked,
      })
      return save(next)
    }
    if (closing) next.rounds[r].turns.push({ from: 'coach', text: closing })
    if (r < rounds - 1 && q) return save(next)
    return finish(next)
  }

  const finish = async (next: MockInterview) => {
    next.current = undefined
    save(next)
    const answers = next.rounds.flatMap((r) => r.answers)
    const summary = answers.length
      ? await aiInterviewSummary(
          role,
          answers.map((a) => ({ q: a.asked, score: a.score, takeaway: a.takeaway })),
        )
      : null
    save({ ...mockById(next.id)!, done: true, summary: summary ?? undefined })
  }

  const send = async (said?: string) => {
    const text = (said ?? (dictating ? speech.transcript : draft)).trim()
    if (!activeRef.current || !text || busyRef.current || !m.current) return
    busyRef.current = true
    speech.stop()
    voice.hush()
    setDraft('')
    speech.setTranscript('')
    const x = questionByNumber(m.current.number)!
    const next: MockInterview = structuredClone(m)
    const r = next.rounds[round]
    const history = [...r.turns]
    r.turns.push({ from: 'student', text })
    save(next)
    setBusy(true)
    try {
      const lastInRound = r.answers.length + (m.current.followUp ? 0 : 1) >= perRound
      const last = lastInRound && round === rounds - 1
      const must = (x.keyPoints ?? []).filter((p) => !/^Watch out:/i.test(p))
      if (m.current.followUp) {
        // The follow-up answer counts too: the question is scored on both answers together, and
        // only ever goes up.
        const ai = await aiInterviewFollowUp(role, x, { last, history, answer: text })
        const prior = r.answers.at(-1)!
        if (ai && ai.results.length === must.length && outOf10(ai.results) > prior.score) {
          prior.score = outOf10(ai.results)
          prior.takeaway = ai.takeaway
          recordDrill(
            x.id,
            {
              verdict: verdictOf(ai.results.map((result) => ({ result }))),
              points: ai.results,
              takeaway: ai.takeaway || undefined,
            },
            m.current.asked,
          )
        }
        return await advance(
          next,
          prior.score,
          ai?.reply || (last ? 'Great, that’s everything I had.' : 'Okay.'),
        )
      }
      const followUps =
        setup.difficulty === 'advanced' ||
        (setup.difficulty === 'adaptive' && next.target === 'hard')
      const ai = await aiInterviewAnswer(role, x, { followUps, last, history, answer: text })
      const points =
        ai && ai.results.length === must.length
          ? ai.results
          : scoreAnswer(x, text).points.map((p) => p.result)
      const score = outOf10(points)
      // Saved like a drill, so scores, coverage and weak spots update
      recordDrill(
        x.id,
        {
          verdict: verdictOf(points.map((result) => ({ result }))),
          points,
          takeaway: ai?.takeaway || undefined,
        },
        m.current.asked,
      )
      r.answers.push({
        number: x.number,
        asked: m.current.asked,
        score,
        takeaway: ai?.takeaway ?? '',
      })
      if (ai?.follow_up) {
        next.current = { ...m.current, followUp: true }
        r.turns.push({ from: 'coach', text: ai.follow_up })
        return save(next)
      }
      return await advance(
        next,
        score,
        ai?.reply || (last ? 'Great, that’s everything I had.' : 'Okay.'),
      )
    } finally {
      busyRef.current = false
      setBusy(false)
      if (activeRef.current && view === 'chat') inputRef.current?.focus()
    }
  }

  // ---- Voice mode
  // The answer ends on a pause (or a tap on the orb) and goes straight to the interviewer.
  const endTurn = () => {
    if (!activeRef.current || busyRef.current) return
    speech.stop()
    const said = speech.transcript.trim()
    speech.setTranscript('')
    if (!said) return setPhase('missed')
    setPhase('thinking')
    send(said)
  }
  const pause = useEffectEvent(endTurn)
  useEffect(() => {
    if (!active || view !== 'voice' || phase !== 'listening' || !speech.transcript) return
    const t = setTimeout(pause, 2500)
    return () => clearTimeout(t)
  }, [active, view, phase, speech.transcript])
  // The orb swells a little while words are arriving.
  const [level, setLevel] = useState(0)
  useEffect(() => {
    if (!speech.transcript) return
    const up = setTimeout(() => setLevel(1), 0)
    const down = setTimeout(() => setLevel(0), 350)
    return () => {
      clearTimeout(up)
      clearTimeout(down)
    }
  }, [speech.transcript])
  const listen = () => {
    if (!activeRef.current) return
    setPhase('listening')
    speech.start()
  }
  const enterVoice = () => {
    if (!activeRef.current || busyRef.current) return
    speech.stop()
    setView('voice')
    setPhase('speaking')
    voice.say(lastCoach ?? '', listen)
  }
  const leaveVoice = () => {
    speech.stop()
    voice.hush()
    setView('chat')
  }

  // The next round of a Superday: a new interviewer, a fresh conversation.
  const startRound = () => {
    if (!activeRef.current || busyRef.current) return
    const next: MockInterview = structuredClone(m)
    next.rounds.push({ turns: [], answers: [] })
    const q = nextQuestion(next, role, lists)
    const opening = roundOpening(next, next.rounds.length - 1)
    next.rounds.at(-1)!.turns.push({ from: 'coach', text: q ? `${opening} ${q.asked}` : opening })
    if (q) next.current = { number: q.question.number, asked: q.asked, followUp: false }
    save(next)
  }

  const end = async () => {
    if (!activeRef.current || busyRef.current) return
    busyRef.current = true
    setBusy(true)
    voice.hush()
    speech.stop()
    try {
      await finish(structuredClone(m))
    } finally {
      busyRef.current = false
      setBusy(false)
    }
  }

  const total = rounds * perRound
  const done = m.rounds.reduce((n, r) => n + r.answers.length, 0)

  return (
    <div className="mock-stage mx-auto flex min-h-0 max-w-[820px] flex-col pt-3">
      <div className="flex h-[50px] shrink-0 items-center justify-between gap-4 pt-1">
        <div className="flex min-w-0 items-center gap-3">
          <button
            type="button"
            onClick={onExit}
            aria-label="Back to Mock Interviews"
            className="-ml-1 flex size-7 shrink-0 items-center justify-center rounded-md text-crumb hover:bg-row hover:text-ink-strong"
          >
            <ChevronLeft className="size-[18px]" strokeWidth={2} />
          </button>
          <p className="min-w-0 truncate text-[12.5px] font-medium text-ink-strong">
            Mock interview
            <span className="font-normal text-muted"> · {setupLine(setup)}</span>
          </p>
        </div>
        <div className="flex shrink-0 items-center gap-1">
          <span className="mr-2 text-[12px] text-muted tabular-nums">
            {rounds > 1 && `Round ${round + 1} of ${rounds} · `}
            {Math.min(done + (m.current && !m.current.followUp ? 1 : 0), total)} of {total}
          </span>
          <button
            type="button"
            onClick={end}
            disabled={busy}
            className="flex h-8 items-center gap-1 rounded-md px-2 text-[12px] text-muted hover:bg-row hover:text-ink-strong"
          >
            <X className="size-3.5" strokeWidth={2} />
            End interview
          </button>
        </div>
      </div>

      {between ? (
        <RoundBreak
          m={m}
          round={round}
          rounds={rounds}
          busy={busy}
          onNext={startRound}
          onEnd={end}
        />
      ) : view === 'voice' ? (
        <VoiceView
          phase={busy ? 'thinking' : phase}
          level={level}
          prompt={lastCoach ?? ''}
          onDone={endTurn}
          onRetry={listen}
          onLeave={leaveVoice}
        />
      ) : (
        <>
          <section
            ref={transcriptRef}
            aria-label="Interview"
            className="mock-transcript min-h-0 flex-1 space-y-5 overflow-y-auto pt-6 pb-6"
          >
            {round === 0 && m.setupTurns && (
              <details className="setup-disclosure rounded-lg border border-card-border px-4 py-3">
                <summary className="cursor-pointer text-[13px] font-medium text-muted hover:text-ink">
                  <Plus size={15} aria-hidden="true" className="setup-show" />
                  <Minus size={15} aria-hidden="true" className="setup-hide" />
                  <span className="setup-show">Show interview setup</span>
                  <span className="setup-hide">Hide interview setup</span>
                </summary>
                <div className="mt-5 space-y-5">
                  <SetupThread turns={m.setupTurns} />
                </div>
              </details>
            )}
            {turns.map((t, i) =>
              t.from === 'coach' ? (
                <p key={i} className="text-[16px] leading-[1.55] text-ink-strong">
                  {t.text}
                </p>
              ) : (
                <div key={i} className="flex justify-end">
                  <p className="max-w-[80%] rounded-lg bg-student px-4 py-2.5 text-[15px] leading-[1.45] whitespace-pre-line text-student-ink">
                    {t.text}
                  </p>
                </div>
              ),
            )}
            {busy && (
              <p className="flex gap-1 py-1" aria-label="Interviewer is thinking">
                {[0, 150, 300].map((delay) => (
                  <span
                    key={delay}
                    className="size-1.5 animate-bounce rounded-full bg-icon-muted"
                    style={{ animationDelay: `${delay}ms` }}
                  />
                ))}
              </p>
            )}
          </section>
          <div className="shrink-0 bg-page pt-2 pb-4">
            {speech.error && (
              <p className="mb-1.5 px-1 text-[12px] text-level-hard">{speech.error}</p>
            )}
            <div className="ai-composer mock-composer flex items-end gap-3 px-3 py-2">
              <textarea
                ref={inputRef}
                aria-label="Your answer"
                rows={1}
                autoFocus
                value={dictating ? speech.transcript : draft}
                readOnly={dictating}
                onChange={(e) => setDraft(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter' && !e.shiftKey) {
                    e.preventDefault()
                    send()
                  }
                }}
                placeholder={dictating ? 'Listening…' : 'Message your interviewer…'}
                className="[field-sizing:content] max-h-48 min-h-8 flex-1 resize-none bg-transparent px-1.5 py-1.5 text-[14.5px] leading-snug text-ink outline-none placeholder:text-placeholder"
              />
              {speechSupported && (
                <button
                  type="button"
                  aria-label={dictating ? 'Stop talking' : 'Answer out loud'}
                  title={dictating ? 'Stop talking' : 'Answer out loud'}
                  aria-pressed={dictating || undefined}
                  onClick={() => {
                    if (dictating) {
                      speech.stop()
                      setDraft(speech.transcript)
                    } else {
                      voice.hush()
                      speech.start(draft)
                    }
                  }}
                  className={cn(
                    'flex size-8 shrink-0 items-center justify-center rounded-full transition-colors',
                    dictating
                      ? 'bg-level-hard/15 text-level-hard'
                      : 'text-icon-muted hover:bg-row hover:text-ink-strong',
                  )}
                >
                  <Mic className="size-4" strokeWidth={2} />
                </button>
              )}
              {canTalk && !(dictating ? speech.transcript : draft).trim() ? (
                <button
                  type="button"
                  aria-label="Talk it through"
                  title="Talk it through"
                  disabled={busy}
                  onClick={enterVoice}
                  className="flex size-8 shrink-0 items-center justify-center rounded-full bg-brand text-page hover:brightness-95 disabled:opacity-40"
                >
                  <AudioLines className="size-4" strokeWidth={2} />
                </button>
              ) : (
                <button
                  type="button"
                  aria-label="Send"
                  disabled={busy || !(dictating ? speech.transcript : draft).trim()}
                  onClick={() => send()}
                  className="flex size-8 shrink-0 items-center justify-center rounded-full bg-brand text-page hover:brightness-95 disabled:opacity-40"
                >
                  <ArrowUp className="size-4" strokeWidth={2.25} />
                </button>
              )}
            </div>
          </div>
        </>
      )}
    </div>
  )
}

const average = (scores: number[]) =>
  scores.length ? Math.round((scores.reduce((a, b) => a + b, 0) / scores.length) * 10) / 10 : null

// Between Superday rounds: how that round went, then on to the next interviewer.
function RoundBreak({
  m,
  round,
  rounds,
  busy,
  onNext,
  onEnd,
}: {
  m: MockInterview
  round: number
  rounds: number
  busy: boolean
  onNext: () => void
  onEnd: () => void
}) {
  const answers = m.rounds[round].answers
  const avg = average(answers.map((a) => a.score))
  return (
    <section
      aria-label="Between rounds"
      className="mt-10 flex flex-col items-center rounded-xl bg-report px-6 py-10 text-center"
    >
      <p className="text-[13px] text-muted">
        Round {round + 1} of {rounds} done
      </p>
      <p className="mt-1 text-[26px] font-semibold text-ink-strong tabular-nums">
        {avg === null ? '—' : `${avg.toFixed(1)}/10`}
      </p>
      <p className="mt-1 text-[13px] text-card-body">
        Average score across {answers.length} questions
      </p>
      <p className="mt-6 text-[14px] text-ink">
        Next up: {INTERVIEWERS[round + 1]}, round {round + 2} of {rounds}.
      </p>
      <div className="mt-4 flex gap-2">
        <button
          type="button"
          onClick={onNext}
          disabled={busy}
          className="flex h-9 items-center rounded-lg bg-brand px-4 text-[13px] font-medium text-page hover:brightness-95"
        >
          Start round {round + 2}
        </button>
        <button
          type="button"
          onClick={onEnd}
          disabled={busy}
          className="flex h-9 items-center rounded-lg border border-card-border-hover px-4 text-[13px] text-ink hover:bg-row"
        >
          End here and see results
        </button>
      </div>
    </section>
  )
}

// The assessment once it's over: how it went overall, per round for a Superday, and each question.
function Results({
  m,
  onExit,
  onNew,
}: {
  m: MockInterview
  onExit: () => void
  onNew: () => void
}) {
  const answers = m.rounds.flatMap((r) => r.answers)
  const avg = average(answers.map((a) => a.score))
  const setup = m.setup as MockSetup
  return (
    <div className="mx-auto max-w-[820px] pt-[47px] pb-16">
      <button
        type="button"
        onClick={onExit}
        className="-ml-1 flex items-center gap-1 rounded-md px-1 text-[12.5px] text-muted hover:bg-row hover:text-ink-strong"
      >
        <ChevronLeft className="size-4" strokeWidth={2} />
        Mock Interviews
      </button>
      <h1 className="mt-3 text-[26px] leading-8 font-semibold text-ink-strong">
        Mock interview results
      </h1>
      <p className="mt-2 text-[13px] text-muted">
        {new Date(m.startedAt).toLocaleDateString(undefined, { month: 'short', day: 'numeric' })} ·{' '}
        {m.role} · {setupLine(setup)}
      </p>

      <section aria-label="How it went" className="mt-8 rounded-xl bg-report p-6">
        <div className="flex flex-wrap items-baseline gap-x-6 gap-y-2">
          <p className="text-[26px] font-semibold text-ink-strong tabular-nums">
            {avg === null ? '—' : `${avg.toFixed(1)}/10`}
          </p>
          <p className="text-[13px] text-card-body">
            Average across {answers.length} {answers.length === 1 ? 'question' : 'questions'}
            {m.rounds.length > 1 &&
              ` · ${m.rounds
                .map((r, i) => {
                  const a = average(r.answers.map((x) => x.score))
                  return `Round ${i + 1}: ${a === null ? '—' : a.toFixed(1)}`
                })
                .join(' · ')}`}
          </p>
        </div>
        {m.summary ? (
          <>
            <p className="mt-4 text-[14.5px] leading-[1.6] text-ink-strong">{m.summary.overall}</p>
            <div className="mt-5 grid gap-6 sm:grid-cols-2">
              <List title="What went well" items={m.summary.strengths} />
              <List title="What to work on" items={m.summary.improve} />
            </div>
          </>
        ) : (
          answers.length === 0 && (
            <p className="mt-3 text-[13px] text-card-body">No questions were answered.</p>
          )
        )}
      </section>

      {answers.length > 0 && (
        <section aria-label="Each question" className="mt-10">
          <h2 className="text-[15px] font-semibold text-ink-strong">Each question</h2>
          <ol className="mt-3 divide-y divide-card-border border-y border-card-border">
            {answers.map((a, i) => (
              <li key={`${a.number}-${i}`} className="flex items-start gap-4 py-3">
                <span className="w-12 shrink-0 pt-px text-[14px] font-semibold text-ink-strong tabular-nums">
                  {a.score}/10
                </span>
                <span className="min-w-0 flex-1">
                  <span className="block text-[14px] text-ink">{a.asked}</span>
                  {a.takeaway && (
                    <span className="mt-0.5 block text-[12.5px] text-card-body">{a.takeaway}</span>
                  )}
                </span>
                <span className="shrink-0 text-[12px] text-muted">{a.number}</span>
              </li>
            ))}
          </ol>
        </section>
      )}

      <div className="mt-8 flex gap-2">
        <button
          type="button"
          onClick={onNew}
          className="flex h-9 items-center rounded-lg bg-brand px-4 text-[13px] font-medium text-page hover:brightness-95"
        >
          New mock interview
        </button>
      </div>
    </div>
  )
}

function List({ title, items }: { title: string; items: string[] }) {
  return (
    <div>
      <p className="text-[13px] font-semibold text-ink-strong">{title}</p>
      <ul className="mt-1.5 list-disc space-y-1 pl-5 text-[13.5px] leading-snug text-ink marker:text-icon-muted">
        {items.map((s) => (
          <li key={s}>{s}</li>
        ))}
      </ul>
    </div>
  )
}
