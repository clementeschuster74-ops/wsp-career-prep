import { ArrowRight, ChevronRight, Minus, Plus, X } from 'lucide-react'
import { useEffect, useEffectEvent, useLayoutEffect, useRef, useState } from 'react'
import { outOf10, scoreAnswer, verdictOf } from '@/data/drill'
import {
  average,
  INTERVIEWERS,
  nextQuestion,
  nextTarget,
  outOf,
  roundOpening,
  setupLine,
  shapeOf,
  type Difficulty,
  type MockSetup,
  type Target,
} from '@/data/mock'
import {
  mockById,
  progressWriteGuard,
  recordDrill,
  saveMock,
  useProgress,
  type MockInterview,
} from '@/data/progress'
import { questionByNumber } from '@/data/questionIndex'
import type { Role } from '@/data/curriculum'
import { aiInterviewAnswer, aiInterviewFollowUp, aiInterviewSummary } from '@/lib/interviewAI'
import { useSpeech } from '@/lib/speech'
import { AIComposer, Typing } from '../shared/AIComposer'
import { Breadcrumb } from '../shared/Breadcrumb'
import { ModeLabel } from '../coach/ModePicker'
import { navigate } from '@/lib/router'
import { cn } from '@/lib/utils'
import { brandButton, secondaryButton } from '../shared/buttons'
import { PAGE_PATH } from '@/lib/routes'
import { useComposerDraft } from '@/lib/composerDraft'
import { useLiveComposer } from '@/lib/liveVoice'
import { LiveVoiceView } from '../shared/LiveVoice'
import { SetupThread } from './MockCoordinator'

// A mock interview in progress, or its results once it's done. While it runs the screen is just
// the interviewer and the candidate: no scores, hints or answers, and no coaching. Each answer is
// scored quietly (and saved like a drill, so the Report Card sees it); the assessment comes at the
// end. A Superday breaks between rounds, each with a new interviewer.
//
// It always starts in the chat (typing or dictating), and the student can switch to voice (GPT-Live)
// any time: it asks the question on the table out loud and listens, and each spoken (or typed)
// answer runs through `send`, the same scored turn as a typed one, so it's saved in the chat and
// the interviewer's next line is spoken.

export function InterviewRunner({
  id,
  active = true,
  onNew,
}: {
  id: string
  active?: boolean
  onNew: () => void
}) {
  const progress = useProgress()
  const m = progress.mocks[id]
  if (!m) return <p className="pt-12 text-[14px] text-muted">This mock interview isn’t here.</p>
  return m.done ? <Results m={m} onNew={onNew} /> : <Running key={m.id} m={m} active={active} />
}

function Running({ m, active }: { m: MockInterview; active: boolean }) {
  const activeRef = useRef(active)
  const busyRef = useRef(false)
  const [interviewValid] = useState(() => progressWriteGuard(m.id))
  const progress = useProgress()
  const lists = { drills: progress.drills, starred: progress.starred }
  const setup = m.setup as MockSetup
  const role = m.role as Role
  const { rounds, perRound } = shapeOf(setup)
  const round = m.rounds.length - 1
  const turns = m.rounds[round].turns
  const answered = m.rounds[round].answers.length
  const between = !m.current && answered >= perRound && round < rounds - 1

  const [draft, setDraft] = useComposerDraft(`mock:${m.id}`)
  const [busy, setBusy] = useState(false)
  const speech = useSpeech()
  const transcriptRef = useRef<HTMLElement>(null)
  const inputRef = useRef<HTMLTextAreaElement>(null)
  // A spoken (or typed) answer in voice: the same turn as a typed one; then what the interviewer
  // said after it, for voice to speak.
  const live = useLiveComposer('mock', async (said) => {
    await send(said)
    const saved = mockById(m.id)?.rounds.at(-1)?.turns ?? []
    const answer = saved.findLastIndex((t) => t.from === 'student')
    return saved
      .slice(answer + 1)
      .map((t) => t.text)
      .join(' ')
  })
  const view = live.voiceActive && !between ? 'voice' : 'chat'
  const dictating = !live.voiceActive && speech.listening
  // Turns fade in as they arrive (as in a drill); opening the chat, or a round, shows it as it stands.
  const [chatFrom, setChatFrom] = useState({ at: `${view} ${round}`, after: turns.length })
  if (chatFrom.at !== `${view} ${round}`)
    setChatFrom({ at: `${view} ${round}`, after: turns.length })
  const arrived = (i: number) => (i >= chatFrom.after ? 'enter-message' : '')
  const rememberDictation = useEffectEvent(() => {
    if (dictating) setDraft(speech.transcript)
  })
  useEffect(() => {
    rememberDictation()
  }, [speech.transcript, dictating])

  const lastCoach = [...turns].reverse().find((t) => t.from === 'coach')?.text
  const pauseMode = useEffectEvent(() => {
    live.onEndVoice()
    if (speech.listening) setDraft(speech.transcript)
    speech.stop()
  })
  useLayoutEffect(() => {
    activeRef.current = active
    if (!active) pauseMode()
    return () => {
      activeRef.current = false
    }
  }, [active])
  // Voice pauses between Superday rounds.
  useEffect(() => {
    if (between) live.voice.end()
  }, [between, live.voice])
  useEffect(() => {
    const transcript = transcriptRef.current
    if (transcript) transcript.scrollTop = transcript.scrollHeight
  }, [turns.length, busy, view])
  useEffect(() => () => pauseMode(), [])
  // The ideal answers load as the interview opens, so a quick first answer doesn't wait for them.
  useEffect(() => {
    void import('@/data/questions')
  }, [])
  // Starting from setup removes the option that had focus: it goes on to the answer box instead.
  useEffect(() => {
    if (activeRef.current && document.activeElement === document.body)
      inputRef.current?.focus({ preventScroll: true })
  }, [])

  const save = (next: MockInterview) => {
    if (interviewValid()) saveMock(next)
  }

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
    const valid = progressWriteGuard(next.id)
    next.current = undefined
    save(next)
    const answers = next.rounds.flatMap((r) => r.answers)
    const summary = answers.length
      ? await aiInterviewSummary(
          role,
          answers.map((a) => ({ q: a.asked, score: a.score, takeaway: a.takeaway })),
        )
      : null
    if (valid()) save({ ...mockById(next.id)!, done: true, summary: summary ?? undefined })
  }

  async function send(said?: string) {
    const text = (said ?? (dictating ? speech.transcript : draft)).trim()
    if (!activeRef.current || !text || busyRef.current || !m.current) return
    busyRef.current = true
    speech.stop()
    setDraft('')
    speech.setTranscript('')
    const x = questionByNumber(m.current.number)!
    const validMock = progressWriteGuard(m.id),
      validQuestion = progressWriteGuard(x.id)
    const valid = () => validMock() && validQuestion()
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
        const ai = await aiInterviewFollowUp(role, x, { last, history, answer: text }, valid)
        if (!valid()) return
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
      const ai = await aiInterviewAnswer(role, x, { followUps, last, history, answer: text }, valid)
      if (!valid()) return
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
      <Breadcrumb mode="mock" current={setupLine(setup)}>
        <div className="ml-auto flex shrink-0 items-center gap-1">
          <span className="mr-2 text-[12.5px] text-muted tabular-nums">
            {rounds > 1 && `Round ${round + 1} of ${rounds} · `}
            {Math.min(done + (m.current && !m.current.followUp ? 1 : 0), total)} of {total}
          </span>
          <button
            type="button"
            onClick={end}
            disabled={busy}
            aria-label="End interview"
            className="flex h-10 items-center gap-1.5 rounded-lg px-3 text-[13px] text-muted hover:bg-row hover:text-ink-strong"
          >
            <X className="size-4" strokeWidth={1.75} aria-hidden="true" />
            {/* Just "End" on small phones, leaving room for the interview's name */}
            End<span className="max-[430px]:hidden">interview</span>
          </button>
        </div>
      </Breadcrumb>

      {between ? (
        <RoundBreak
          m={m}
          round={round}
          rounds={rounds}
          busy={busy}
          onNext={startRound}
          onEnd={end}
        />
      ) : (
        <>
          {view === 'voice' ? (
            <LiveVoiceView fit voice={live.voice} snapshot={live.snapshot} line={lastCoach} />
          ) : (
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
                  <p
                    key={i}
                    className={`${arrived(i)} wsp-conversation-message`}
                    data-speaker="coach"
                  >
                    {t.text}
                  </p>
                ) : (
                  <div key={i} className={`${arrived(i)} flex justify-end`} data-speaker="student">
                    <p className="wsp-conversation-message" data-speaker="student">
                      {t.text}
                    </p>
                  </div>
                ),
              )}
              {busy && <Typing label="Interviewer is thinking" />}
            </section>
          )}
          {/* Pinned, so where the stage has to scroll (a narrow, short screen) the controls stay in view */}
          <div className="mock-dock sticky bottom-0 z-10 shrink-0 bg-page pt-2 pb-4">
            <AIComposer
              inputRef={inputRef}
              label="Your answer"
              placeholder="Answer the interviewer"
              value={dictating ? speech.transcript : draft}
              onChange={setDraft}
              onSend={() => {
                if (!live.voiceActive) return void send()
                live.send(draft.trim())
                setDraft('')
              }}
              busy={busy}
              disabled={!active}
              dictating={dictating}
              error={live.status || (view === 'chat' ? speech.error : null)}
              voiceActive={live.voiceActive}
              voiceMicOff={live.voiceMicOff}
              voiceReady={live.voiceReady}
              onMuteVoice={live.onMuteVoice}
              onEndVoice={live.onEndVoice}
              onVoice={() => {
                if (dictating) {
                  speech.stop()
                  setDraft(speech.transcript)
                }
                live.start(lastCoach)
              }}
              onDictate={() => {
                if (dictating) {
                  speech.stop()
                  setDraft(speech.transcript)
                } else speech.start(draft)
              }}
              actions={[]}
              mode={<ModeLabel mode="mock" />}
            />
          </div>
        </>
      )}
    </div>
  )
}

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
      className="mt-10 flex flex-col items-center rounded-xl border border-card-border bg-surface px-6 py-10 text-center"
    >
      <p className="text-[13px] text-muted">
        Round {round + 1} of {rounds} done
      </p>
      <p className="mt-1 text-[26px] font-semibold text-ink-strong tabular-nums">{outOf(avg)}</p>
      <p className="mt-1 text-[13px] text-card-body">
        Average score across {answers.length} questions
      </p>
      <p className="mt-6 text-[14px] text-ink">
        Next up: {INTERVIEWERS[round + 1]}, round {round + 2} of {rounds}.
      </p>
      <div className="mt-4 flex flex-wrap justify-center gap-2">
        <button
          type="button"
          onClick={onNext}
          disabled={busy}
          className={cn(brandButton, 'px-4 text-[13px]')}
        >
          Start round {round + 2}
        </button>
        <button
          type="button"
          onClick={onEnd}
          disabled={busy}
          className={cn(secondaryButton, 'px-4 text-[13px]')}
        >
          End here and see results
        </button>
      </div>
    </section>
  )
}

// The assessment once it's over: how it went overall, per round for a Superday, and each question.
function Results({ m, onNew }: { m: MockInterview; onNew: () => void }) {
  const answers = m.rounds.flatMap((r) => r.answers)
  const avg = average(answers.map((a) => a.score))
  const setup = m.setup as MockSetup
  return (
    <div className="mx-auto max-w-[820px] pt-3 pb-16">
      <Breadcrumb mode="mock" current="Results" />
      <h2 className="mt-6 text-[24px] leading-8 font-semibold tracking-[-0.025em] text-ink-strong">
        Mock interview results
      </h2>
      <p className="mt-2 text-[13px] text-muted">
        {new Date(m.startedAt).toLocaleDateString(undefined, { month: 'short', day: 'numeric' })} ·{' '}
        {m.role} · {setupLine(setup)}
      </p>

      <section
        aria-label="How it went"
        className="mt-8 rounded-xl border border-card-border bg-surface p-6"
      >
        <div className="flex flex-wrap items-baseline gap-x-6 gap-y-2">
          <p className="text-[26px] font-semibold text-ink-strong tabular-nums">{outOf(avg)}</p>
          <p className="text-[13px] text-card-body">
            Average across {answers.length} {answers.length === 1 ? 'question' : 'questions'}
            {m.rounds.length > 1 &&
              ` · ${m.rounds
                .map((r, i) => `Round ${i + 1}: ${outOf(average(r.answers.map((x) => x.score)))}`)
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
        <section aria-labelledby="mock-results-questions" className="mt-10">
          <h3 id="mock-results-questions" className="text-[15px] font-semibold text-ink-strong">
            Each question
          </h3>
          <ol className="mt-3 divide-y divide-card-border border-y border-card-border">
            {answers.map((a, i) => (
              <li key={`${a.number}-${i}`}>
                <button
                  type="button"
                  onClick={() => navigate(`${PAGE_PATH['question-bank']}/${a.number}`)}
                  className="-mx-2 flex w-[calc(100%+16px)] items-start gap-4 rounded-lg px-2 py-3 text-left hover:bg-row"
                >
                  <span className="w-14 shrink-0 pt-px text-[14px] font-semibold text-ink-strong tabular-nums">
                    {outOf(a.score)}
                  </span>
                  <span className="min-w-0 flex-1">
                    <span className="block text-[14px] text-ink">{a.asked}</span>
                    {a.takeaway && (
                      <span className="mt-0.5 block text-[12.5px] text-card-body">
                        {a.takeaway}
                      </span>
                    )}
                  </span>
                  <span className="flex shrink-0 items-center gap-1 text-[12px] text-muted">
                    {a.number}
                    <ChevronRight className="size-4" strokeWidth={1.75} aria-hidden="true" />
                  </span>
                </button>
              </li>
            ))}
          </ol>
        </section>
      )}

      <div className="mt-8 flex gap-2">
        <button type="button" onClick={onNew} className="interview-primary">
          New mock interview
          <ArrowRight size={17} aria-hidden="true" />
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
