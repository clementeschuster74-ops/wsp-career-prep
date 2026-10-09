import { Eye, X } from 'lucide-react'
import { lazy, Suspense, useEffect, useEffectEvent, useRef, useState } from 'react'
import {
  coachTurn,
  explainFromKeyPoints,
  pickWording,
  markHelped,
  qualityOf,
  RETRY_COACHING,
  WHOLE_ANSWER,
  scoreAnswer,
  scoreFromAI,
  outOf10,
  wantsRetry,
  type DrillScore,
} from '@/data/drill'
import { conceptRecords } from '@/data/focus'
import {
  drillHistory,
  newConversation,
  recordDrill,
  recordSessionConcept,
  saveConversation,
  useProgress,
} from '@/data/progress'
import type { Question } from '@/data/questions'
import { coachReply, findLesson } from '@/data/sessions'
import { syllabusFor } from '@/data/syllabus'
import { aiSession } from '@/lib/sessionAI'
import { aiAttempt, aiChat, aiExplain } from '@/lib/drillAI'
import { speechSupported, useSpeech, useVoice } from '@/lib/speech'
import { cn } from '@/lib/utils'
import { useComposerDraft } from '@/lib/composerDraft'
import { AIComposer, Typing, attachQuestion } from '../shared/AIComposer'
import { AnswerText } from './AnswerText'
import { Orb, type OrbState } from './Orb'
import { loadDrillMode, saveDrillMode, type DrillMode } from '@/lib/drillMode'

const QuestionPicker = lazy(() => import('../session/QuestionPicker'))

// The drill: one chat about one question, beside it. Three ways in, all into the same thread:
//   voice   the orb; the interviewer asks out loud, you answer out loud, words stay hidden until
//           the exchange ends (like an interview), then the whole thing shows up in the chat
//   dictate the mic fills the message box as you talk; edit, then send
//   type    the message box
// The flow: answer, at most one follow-up, a scored result, then questions about this one answer.
// Wandering past the question twice earns an offer to continue in the question's study session.
type Msg =
  | { id: number; from: 'coach' | 'student'; text: string }
  | { id: number; from: 'result'; score: DrillScore; text: string }
  | { id: number; from: 'handoff'; text: string }

// While answering: `attempt` 1, or 2 after coaching (`first` is how attempt 1 scored). `reasked`
// once a non-answer got the question again; `helped` once they were taught it and are saying it
// back. The app caps it there: at most two scored attempts.
type Stage =
  | {
      kind: 'answer'
      attempt: 1 | 2
      reasked?: boolean
      helped?: boolean
      // Asked once more for the whole answer after a retry that only gave a piece of it.
      nudged?: boolean
      first?: DrillScore
    }
  | { kind: 'done'; score: DrillScore; drift: number }
  // Switched in place to the question's study session; `current` is the concept being taught.
  | { kind: 'study'; current: string | null }

// Voice-mode steps: the interviewer talking, the student talking, between turns, or nothing heard.
export type VoicePhase = 'speaking' | 'listening' | 'thinking' | 'missed'

// A message before it gets its id (Omit applied to each kind of message).
type NewMsg = Msg extends infer M ? (M extends Msg ? Omit<M, 'id'> : never) : never

let nextId = 0

export function DrillPanel({
  question: base,
  startMode,
  onClose,
  onShowAnswer,
  onNext,
  onSwitchQuestion,
}: {
  question: Question
  startMode: DrillMode
  onClose: () => void
  // Ends the drill and reveals the ideal answer (nothing is recorded unless it was already scored).
  onShowAnswer?: () => void
  onNext?: () => void
  // Moves the drill to another question, picked from the bank (the + menu).
  onSwitchQuestion?: (question: Question) => void
}) {
  const [picking, setPicking] = useState(false)
  // The wording asked this time (the main one or a variant). Everything below sees the question
  // as asked, so scoring and replies follow the interviewer's actual words.
  const [asked, setAsked] = useState(() => pickWording(base, drillHistory(base.id)?.asked))
  const x = { ...base, q: asked }
  const lesson = findLesson(x.lesson)?.lesson
  const [messages, setMessages] = useState<Msg[]>(() => [
    { id: ++nextId, from: 'coach', text: asked },
  ])
  const [stage, setStage] = useState<Stage>({ kind: 'answer', attempt: 1 })
  const [view, setView] = useState<'chat' | 'voice'>(startMode === 'voice' ? 'voice' : 'chat')
  // Messages fade in as they arrive in the chat; opening the chat (or coming back to it from
  // voice) shows the conversation so far as it stands.
  const [chatFrom, setChatFrom] = useState({ view, after: messages[messages.length - 1].id })
  if (chatFrom.view !== view) setChatFrom({ view, after: messages[messages.length - 1].id })
  const arrived = (id: number) => id > chatFrom.after && 'enter-message'
  const [phase, setPhase] = useState<VoicePhase>('thinking')
  const [voiceMuted, setVoiceMuted] = useState(false)
  const voiceLive = useRef(startMode === 'voice')
  // A drill that opens talking has no focused control left (its Drill button is gone): the orb
  // takes focus, once. Voice started from the composer keeps focus on End voice instead.
  const [focusOrb, setFocusOrb] = useState(startMode === 'voice')
  const mutedRef = useRef(false)
  const playback = useRef(0)
  const [draft, setDraft] = useComposerDraft(`drill:${base.id}`)
  const [dictating, setDictating] = useState(false)
  const speech = useSpeech()
  const voice = useVoice()
  const endRef = useRef<HTMLDivElement>(null)
  const rootRef = useRef<HTMLElement>(null)
  const inputRef = useRef<HTMLTextAreaElement>(null)
  const rememberDictation = useEffectEvent(() => {
    if (!dictating) return
    setDraft(speech.transcript)
    if (speech.error) setDictating(false)
  })
  useEffect(() => {
    rememberDictation()
  }, [speech.transcript, speech.error, dictating])

  const add = (...ms: NewMsg[]) =>
    setMessages((prev) => [...prev, ...ms.map((m) => ({ ...m, id: ++nextId }) as Msg)])

  // One student turn, from any mode. Returns what the interviewer says next, and whether the
  // drill just finished (results are for reading, so voice mode steps aside for them).
  // The conversation so far as plain turns, for the AI's context.
  const history = () =>
    messages.map((m) => ({
      from: m.from === 'student' ? ('student' as const) : ('coach' as const),
      text: m.text,
    }))

  // One student turn, from any mode. AI scores and replies when it's set up; otherwise the local
  // rules do. Returns what the interviewer says next, and whether the drill just finished (results
  // are for reading, so voice mode steps aside for them).
  const [busy, setBusy] = useState(false)
  const respond = async (text: string): Promise<{ say: string; finished?: boolean }> => {
    add({ from: 'student', text })
    setBusy(true)
    try {
      if (stage.kind === 'answer') {
        const final = stage.attempt === 2 || !!stage.helped
        const ai = await aiAttempt(x, {
          attempt: stage.attempt,
          final,
          helped: !!stage.helped,
          nudged: !!stage.nudged,
          history: history(),
          answer: text,
        })
        const fromAI = ai && scoreFromAI(x, ai)
        let score = fromAI || scoreAnswer(x, text)
        const quality = fromAI ? ai.quality : qualityOf(score, text)

        // Not an answer: ask again (in another wording when there is one), once. Still nothing:
        // teach it briefly and have them say it back. Neither counts as an attempt.
        if (quality === 'non_answer' && !stage.helped) {
          if (!stage.reasked) {
            const next = pickWording(base, drillHistory(base.id)?.asked, asked)
            setAsked(next)
            const line = `${(fromAI && ai.reply) || 'No problem, let’s try that again.'} ${next}`
            add({ from: 'coach', text: line })
            setStage({ ...stage, reasked: true })
            return { say: line }
          }
          const taught = (await aiExplain(x, history()))?.explanation || explainFromKeyPoints(x)
          const sayBack = `${taught} Now give me the answer in your own words.`
          add({ from: 'coach', text: sayBack })
          setStage({ ...stage, helped: true })
          return { say: sayBack }
        }

        // A retry that only adds the missing piece (or answers the pointer like a follow-up
        // question) isn't the whole answer. What gets scored is one complete answer, so ask for it
        // once more; the answer after that is scored as is.
        if (quality === 'fragment' && !stage.nudged) {
          const line = (fromAI && ai.reply) || WHOLE_ANSWER
          add({ from: 'coach', text: line })
          setStage({ ...stage, nudged: true })
          return { say: line }
        }

        // Short of strong on the first try: one piece of coaching, then one more full attempt.
        if (!final && quality !== 'strong') {
          const coaching = (fromAI && ai.reply) || RETRY_COACHING
          add({ from: 'coach', text: coaching })
          setStage({ kind: 'answer', attempt: 2, reasked: stage.reasked, first: score })
          return { say: coaching }
        }

        if (stage.first)
          score = { ...score, first: outOf10(stage.first.points.map((p) => p.result)) }
        if (stage.helped) score = markHelped(score)
        recordDrill(
          x.id,
          {
            verdict: score.verdict,
            points: score.points.map((p) => p.result),
            helped: score.helped,
            takeaway: score.takeaway,
          },
          asked,
        )
        const close =
          (fromAI && ai.reply) ||
          (stage.helped ? 'Good, that’s the answer in your own words.' : 'Here’s how you did.')
        add({ from: 'result', score, text: close })
        setStage({ kind: 'done', score, drift: 0 })
        return { say: close, finished: true }
      }
      if (stage.kind === 'done') {
        const ai = await aiChat(x, stage.score.points, history(), text)
        const retry = ai ? ai.wants_retry : wantsRetry(text)
        if (retry) {
          const again = `Sure. From the top: ${x.q}`
          add({ from: 'coach', text: again })
          setStage({ kind: 'answer', attempt: 1 })
          return { say: again }
        }
        // Off topic once: a nudge back (the AI's own reply). Off topic again: the handoff.
        const offTopic = ai ? ai.off_topic : null
        const turn = ai
          ? offTopic && stage.drift >= 1
            ? coachTurn(x, stage.score, '', 1)
            : { kind: offTopic ? ('redirect' as const) : ('explain' as const), text: ai.reply }
          : coachTurn(x, stage.score, text, stage.drift)
        add({ from: turn.kind === 'handoff' ? 'handoff' : 'coach', text: turn.text })
        setStage({ ...stage, drift: turn.kind === 'explain' ? stage.drift : stage.drift + 1 })
        return { say: turn.text }
      }
      const reply = await studyTurn(text, stage.current)
      const say = reply?.reply || coachReply(studyTurns.current++)
      add({ from: 'coach', text: say })
      if (reply) setStage({ kind: 'study', current: reply.current })
      return { say }
    } finally {
      setBusy(false)
    }
  }

  // ---- Study session, in place: the drill switches to the question's study session right here,
  // the conversation so far staying above. It's the same tutor as the session page
  // (server/session.ts), tracking concepts and saving progress, and it opens knowing this
  // drill and the student's record on the session's concepts.
  const progress = useProgress()
  const syllabus = lesson ? syllabusFor(lesson.id) : []
  const studyStatus = Object.fromEntries(
    Object.entries((lesson && progress.sessions[lesson.id]) || {}).map(([id, v]) => [id, v.status]),
  )
  const studyTurns = useRef(0)
  const studyTurn = async (text: string, current: string | null) => {
    if (!lesson || !syllabus.length) return null
    const last = [...messages].reverse().find((m) => m.from === 'result')
    const reply = await aiSession({
      lesson: { title: lesson.title, intro: lesson.intro },
      syllabus,
      status: studyStatus,
      current,
      focus: null,
      record: conceptRecords(
        syllabus.map((i) => i.id),
        progress.drills,
      ),
      fromDrill:
        last && last.from === 'result'
          ? {
              number: base.number,
              q: x.q,
              score: outOf10(
                last.score.points.map((p) => p.result),
                last.score.helped,
              ),
              takeaway: last.score.takeaway ?? '',
            }
          : null,
      inline: true,
      history: history(),
      text,
    })
    if (!reply) return null
    for (const u of reply.updates) recordSessionConcept(lesson.id, u.concept, u.status)
    const marked = reply.updates.map((u) => u.concept)
    if (marked.length) setStudyCovered((c) => [...c, ...marked.filter((id) => !c.includes(id))])
    return reply
  }
  // Saved as one of the session's conversations (from this drill), drill exchange included, so it
  // can be reopened from the session page and continued there.
  const [studyConvo, setStudyConvo] = useState<{ id: string; startedAt: number } | null>(null)
  const [studyCovered, setStudyCovered] = useState<string[]>([])
  const studyCurrent = stage.kind === 'study' ? stage.current : null
  useEffect(() => {
    if (!studyConvo || !lesson) return
    saveConversation({
      id: studyConvo.id,
      lessonId: lesson.id,
      startedAt: studyConvo.startedAt,
      origin: { kind: 'drill', number: base.number },
      messages: messages.map((m) => ({
        from: m.from === 'student' ? 'student' : 'coach',
        text: m.text,
      })),
      current: studyCurrent,
      covered: studyCovered,
    })
  }, [studyConvo, lesson, base.number, messages, studyCurrent, studyCovered])
  const becomeStudy = async () => {
    if (!lesson) return
    setStage({ kind: 'study', current: null })
    setStudyConvo(newConversation())
    setBusy(true)
    const reply = await studyTurn('', null)
    setBusy(false)
    // Says first that this is one of the real study sessions, also under Study Sessions, started
    // here; the coach (or, without AI, a plain question) picks up from there.
    const lead = `OK, this question is covered in our ${lesson.title} study session. You can always find it under Study Sessions, but we'll start it right here.`
    const say = `${lead} ${
      reply?.reply ||
      'Before we get into it, what do you already know about this, and which part feels least clear?'
    }`
    add({ from: 'coach', text: say })
    setStage({ kind: 'study', current: reply?.current ?? null })
    if (view === 'voice') ask(say)
  }
  const openStudy = lesson ? becomeStudy : undefined

  // ---- Voice mode. Mute turns off only the mic: the interviewer still speaks.
  // The interviewer's latest line, asked out loud and shown as a caption under the orb.
  const lastLine = [...messages]
    .reverse()
    .find((m) => m.from === 'coach' || m.from === 'handoff')?.text
  const ask = (text: string) => {
    if (!voiceLive.current) return
    const turn = ++playback.current
    speech.stop()
    setPhase('speaking')
    voice.say(text, () => {
      if (turn !== playback.current || !voiceLive.current) return
      setPhase('listening')
      if (!mutedRef.current) speech.start()
    })
  }
  // The student's turn ends (a pause, a tap on the orb, or a typed message sent from the composer)
  // and goes straight to the interviewer, as in a real conversation; the chat shows it afterward.
  const endTurn = async (typed = '') => {
    if (!voiceLive.current || busy || (mutedRef.current && !typed)) return
    speech.stop()
    const said = [speech.transcript.trim(), typed].filter(Boolean).join(' ')
    if (!said) return setPhase('missed')
    if (typed) setDraft('')
    // A typed answer can arrive while the interviewer is still talking: cut the line off, so its
    // end doesn't open the mic while the interviewer is thinking.
    playback.current++
    voice.hush()
    setPhase('thinking')
    const next = await respond(said)
    if (!voiceLive.current) return
    speech.setTranscript('')
    if (next.finished) {
      voice.say(next.say)
      voiceLive.current = false
      setView('chat')
    } else ask(next.say)
  }
  // The mic is off when muted, or closed on the student's turn (nothing heard, a mic error); the
  // toggle shows that, and pressing it then opens the mic.
  const micOff = voiceMuted || (!speech.listening && (phase === 'listening' || phase === 'missed'))
  const toggleMute = () => {
    mutedRef.current = !micOff
    setVoiceMuted(mutedRef.current)
    if (mutedRef.current) speech.stop()
    else if (!busy && !voice.speaking) {
      setPhase('listening')
      speech.start(speech.transcript)
    }
  }
  const enterVoice = () => {
    voiceLive.current = true
    mutedRef.current = false
    setVoiceMuted(false)
    saveDrillMode('voice')
    if (dictating) setDraft(speech.transcript)
    speech.setTranscript('')
    setDictating(false)
    speech.stop()
    setView('voice')
    ask(lastLine ?? x.q)
  }
  // Starting the question over (Try again, another wording). If they'd been talking, it goes back
  // to voice mode and asks out loud; otherwise it stays in the chat.
  const restartWith = (line: string) => {
    add({ from: 'coach', text: line })
    setStage({ kind: 'answer', attempt: 1 })
    if (loadDrillMode() === 'voice' && speechSupported) {
      voiceLive.current = true
      setView('voice')
      ask(line)
    }
  }
  const leaveVoice = () => {
    playback.current++
    voiceLive.current = false
    saveDrillMode('chat')
    if (speech.transcript.trim())
      setDraft([draft.trim(), speech.transcript.trim()].filter(Boolean).join(' '))
    speech.stop()
    voice.hush()
    setView('chat')
    setFocusOrb(false)
    // End voice leaves with the voice view: focus goes on to the message box
    setTimeout(() => inputRef.current?.focus({ preventScroll: true }), 0)
  }

  // Start the way the student last answered: talking, or in the chat, with the question in view
  // above the message box (short screens, 200% zoom).
  const begin = useEffectEvent(() => {
    if (startMode === 'voice') return ask(x.q)
    inputRef.current?.focus({ preventScroll: true })
    endRef.current?.scrollIntoView?.({ block: 'nearest' })
  })
  const end = useEffectEvent(() => {
    playback.current++
    if (voiceLive.current && speech.transcript.trim())
      setDraft([draft.trim(), speech.transcript.trim()].filter(Boolean).join(' '))
    voiceLive.current = false
    speech.stop()
    voice.hush()
  })
  useEffect(() => {
    const t = setTimeout(begin, 0)
    return () => {
      clearTimeout(t)
      end()
    }
  }, [])

  // A pause of a couple of seconds ends the student's turn, as it would in conversation.
  const pause = useEffectEvent(endTurn)
  useEffect(() => {
    if (view !== 'voice' || voiceMuted || phase !== 'listening' || !speech.transcript) return
    const t = setTimeout(pause, 2500)
    return () => clearTimeout(t)
  }, [view, voiceMuted, phase, speech.transcript])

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

  // Dictation writes into the message box as the student talks.
  const shown = dictating ? speech.transcript : draft
  const toggleDictate = () => {
    if (dictating) {
      speech.stop()
      setDraft(speech.transcript)
      setDictating(false)
    } else {
      setDictating(true)
      speech.start(draft)
    }
  }
  const send = () => {
    if (dictating) {
      speech.stop()
      setDictating(false)
    }
    const text = shown.trim()
    if (!text || busy) return
    setDraft('')
    speech.setTranscript('')
    respond(text)
  }

  const lastFrom = messages.at(-1)?.from
  useEffect(() => {
    // The conversation is part of the page: as it grows, the page scrolls to keep the newest
    // message in view above the message box.
    // A result is read from the top, so it scrolls to the score instead.
    const results = rootRef.current?.querySelectorAll('[aria-label="Drill result"]')
    const result = lastFrom === 'result' ? results?.[results.length - 1] : null
    if (result) result.scrollIntoView({ block: 'start', behavior: 'smooth' })
    else if (messages.length > 1)
      endRef.current?.scrollIntoView({ block: 'nearest', behavior: 'smooth' })
  }, [messages.length, lastFrom])
  // Voice mode sits at the drill's bottom, right above the pinned message box: bring it into view
  // so the orb, caption and status aren't left under the box or below the fold on short screens.
  useEffect(() => {
    if (view === 'voice') rootRef.current?.scrollIntoView?.({ block: 'end' })
  }, [view])

  return (
    // The Coach's panel beside the question's card (a sheet on smaller screens), which scrolls:
    // its header stays at the top and the message box at the bottom, in voice and chat alike.
    <section
      ref={rootRef}
      aria-label={stage.kind === 'study' ? 'Study session' : 'Drill'}
      className="flex flex-1 flex-col"
    >
      {/* What this is, and the ways out: give up and see the answer, or just close. A study session
          doesn't show its concepts here; the coach says what it covers, and tracks them behind
          the scenes. */}
      <div className="sticky top-0 z-10 flex min-h-14 shrink-0 items-center gap-1 border-b border-card-border bg-page pr-2 pl-5">
        <h2 className="mr-auto text-[15px] font-semibold text-ink-strong">
          {stage.kind === 'study' ? 'Study session' : 'Practice with Coach'}
        </h2>
        {onShowAnswer && stage.kind !== 'study' && (
          <button
            type="button"
            onClick={() => {
              speech.stop()
              voice.hush()
              onShowAnswer()
            }}
            className="flex h-9 shrink-0 items-center gap-1.5 rounded-lg px-2.5 text-[12.5px] text-muted hover:bg-row hover:text-ink-strong"
          >
            <Eye className="size-3.5" strokeWidth={2} />
            Show answer
          </button>
        )}
        <button
          type="button"
          aria-label="Close practice"
          title="Close"
          onClick={onClose}
          className="flex size-10 shrink-0 items-center justify-center rounded-lg text-icon-muted hover:bg-row hover:text-ink-strong"
        >
          <X className="size-[18px]" strokeWidth={2} />
        </button>
      </div>

      {view === 'voice' ? (
        <VoiceView
          autoFocus={focusOrb}
          line={lastLine}
          phase={phase}
          level={level}
          onDone={endTurn}
          muted={voiceMuted}
          error={speech.error}
        />
      ) : (
        <div className="flex-1 space-y-4 px-5 py-4">
          {messages.map((m) =>
            m.from === 'coach' ? (
              <p
                key={m.id}
                className={cn('text-[14.5px] leading-[1.55] text-ink-strong', arrived(m.id))}
              >
                {m.text}
              </p>
            ) : m.from === 'student' ? (
              <div key={m.id} className="flex justify-end">
                <p
                  data-speaker="student"
                  className={cn(
                    'max-w-[85%] rounded-lg bg-student px-3.5 py-2 text-[14.5px] leading-[1.45] whitespace-pre-line text-student-ink',
                    arrived(m.id),
                  )}
                >
                  {m.text}
                </p>
              </div>
            ) : m.from === 'result' ? (
              <ResultCard
                key={m.id}
                className={arrived(m.id) || undefined}
                score={m.score}
                debrief={m.text}
                ideal={x.a}
                onStudy={openStudy}
                // A retry is asked in one of the question's other wordings, when it has them
                onRetry={() => {
                  const next = pickWording(base, drillHistory(base.id)?.asked, asked)
                  setAsked(next)
                  restartWith(`Sure. From the top: ${next}`)
                }}
                onNext={onNext}
              />
            ) : (
              <div key={m.id} className={cn('space-y-3', arrived(m.id))}>
                <p className="text-[14.5px] leading-[1.55] text-ink-strong">{m.text}</p>
                {lesson && openStudy && stage.kind !== 'study' && (
                  <button
                    type="button"
                    onClick={openStudy}
                    className="flex h-8 items-center gap-1.5 rounded-lg bg-brand px-3 text-[12.5px] font-medium text-page hover:brightness-95"
                  >
                    Continue as study session: {lesson.title}
                  </button>
                )}
              </div>
            ),
          )}
          {busy && <Typing label="Coach is thinking" />}
          {/* Kept in view above the pinned message box as the conversation grows */}
          <div ref={endRef} className="scroll-mb-28" />
        </div>
      )}

      {/* Pinned to the bottom of the panel; the same bar in chat and voice */}
      <div className="sticky bottom-0 z-10 bg-page px-3 pt-2 pb-[max(12px,env(safe-area-inset-bottom))]">
        <AIComposer
          inputRef={inputRef}
          label="Message"
          placeholder={stage.kind === 'answer' ? 'Type your answer…' : undefined}
          value={shown}
          onChange={setDraft}
          onSend={view === 'voice' ? () => endTurn(draft.trim()) : send}
          busy={busy}
          dictating={dictating}
          error={view === 'chat' ? speech.error : null}
          onDictate={toggleDictate}
          onVoice={enterVoice}
          voiceActive={view === 'voice'}
          voiceMicOff={micOff}
          onMuteVoice={toggleMute}
          onEndVoice={leaveVoice}
          // Next and closing live on the card and the panel's header; files have no place in a
          // spoken answer's scoring, so the one action is another question.
          actions={
            onSwitchQuestion
              ? [
                  {
                    ...attachQuestion(() => setPicking(true)),
                    detail: 'Choose a different question',
                  },
                ]
              : []
          }
        />
      </div>
      {picking && (
        <Suspense fallback={null}>
          <QuestionPicker
            lessonId={base.lesson}
            title="Practice a different question"
            note="The Coach asks it here next. Its answer stays hidden."
            onClose={(picked) => {
              setPicking(false)
              if (picked && picked.id !== base.id) onSwitchQuestion?.(picked)
              else inputRef.current?.focus()
            }}
          />
        </Suspense>
      )}
    </section>
  )
}

// Voice mode above the composer, quiet as a call: the orb shows who is talking, the interviewer's
// line sits under it as a muted caption (for a quiet speaker, a noisy room, or reading along), and
// one short line covers only what the orb can't (listening, muted, nothing heard, a mic error).
// Screen readers hear every change through that line. Mute and end live in the composer below,
// always in view: the orb shrinks on short screens (and the page or mock stage scrolls, with the
// composer pinned, only when even a small orb doesn't fit). In a fixed-height stage (`fit`, the mock
// interview) it takes exactly the room left; on the drill's scrolling page it follows screen height.
export function VoiceView({
  autoFocus = false,
  fit = false,
  line,
  phase,
  level,
  onDone,
  muted,
  error,
}: {
  autoFocus?: boolean
  fit?: boolean
  line?: string
  phase: VoicePhase
  level: number
  // Ends the answer from the orb; without it (GPT-Live hears the end itself) the orb is just a picture.
  onDone?: () => void
  muted: boolean
  error?: string | null
}) {
  const orbState: OrbState =
    phase === 'speaking' ? 'speaking' : phase === 'listening' ? 'listening' : 'thinking'
  const hearing = phase === 'listening' && !muted
  const canEnd = hearing && !!onDone
  // The mic toggle below is the one way to reopen the mic.
  const retry = 'Turn the mic on to try again.'
  const cue = muted
    ? 'Microphone muted'
    : error
      ? retry
      : {
          speaking: 'Interviewer speaking',
          listening: 'Listening…',
          thinking: 'Thinking…',
          missed: `Didn’t catch that. ${retry}`,
        }[phase]
  return (
    <div className="flex min-h-min flex-1 flex-col items-center px-6 pt-2 pb-2">
      <div
        className={cn(
          'flex w-full flex-1 items-end justify-center',
          // The drill grows to hold the full orb; the mock's fixed stage shrinks it to fit
          fit ? '[container-type:size] min-h-10' : 'min-h-min',
        )}
      >
        <button
          type="button"
          autoFocus={autoFocus}
          aria-label={canEnd ? 'I’m done answering' : 'Interviewer'}
          onClick={canEnd ? () => onDone!() : undefined}
          className={cn('rounded-full', !canEnd && 'cursor-default')}
        >
          <Orb
            state={orbState}
            level={hearing ? level : 0}
            size={fit ? 'min(180px, 100cqh)' : 'clamp(64px, 22dvh, 180px)'}
          />
        </button>
      </div>

      {line && (
        <p
          // Focusable so a long line can be scrolled from the keyboard
          tabIndex={0}
          className="mt-[clamp(4px,2dvh,16px)] max-h-[4.5lh] w-full max-w-[64ch] shrink-0 overflow-y-auto text-center text-[14px] leading-[1.5] text-muted"
        >
          {line}
        </p>
      )}

      {/* Keeps its line when the cue is for screen readers only, so nothing jumps as it shows */}
      <div className="mt-1 min-h-lh w-full shrink-0 text-center text-[14px]">
        {error && (
          <p role="alert" className="text-level-hard">
            {error}
          </p>
        )}
        <p
          role="status"
          className={cn(
            phase === 'missed' && !muted ? 'text-ink-strong' : 'text-muted',
            !muted && !error && (phase === 'speaking' || phase === 'thinking') && 'sr-only',
          )}
        >
          {/* Each new cue fades in over the last */}
          <span key={cue} className="enter-fade">
            {cue}
          </span>
        </p>
      </div>
    </div>
  )
}

// The scored result, written like a chat reply: the score, the coach's debrief, what was missed,
// how a stronger answer sounds, and what to do next.
function ResultCard({
  className,
  score,
  debrief,
  ideal,
  onRetry,
  onStudy,
  onNext,
}: {
  className?: string
  score: DrillScore
  debrief: string
  ideal: string
  onRetry: () => void
  onStudy?: () => void
  onNext?: () => void
}) {
  const points = score.points.map((p) => p.result)
  const ten = outOf10(points, score.helped)
  // What was missed: the AI's sentences, or (scored without AI) the key points that fell short.
  const missed = score.missed ?? score.points.filter((p) => p.result !== 'hit').map((p) => p.point)
  const next = [
    {
      label: 'Try again',
      detail: ten === 10 ? 'Redo it to lock it in.' : 'Redo it and aim for a 10.',
      onClick: onRetry,
    },
    onStudy && {
      label: 'Study the concepts',
      detail: 'Learn this question’s concepts in a guided study session.',
      onClick: onStudy,
    },
    onNext && { label: 'Next question', detail: 'Move on to the next one.', onClick: onNext },
  ].filter((o) => !!o)
  return (
    <section
      aria-label="Drill result"
      // Scrolled to below the panel's header
      className={cn(
        'scroll-mt-18 space-y-4 text-[14.5px] leading-[1.6] text-ink-strong',
        className,
      )}
    >
      <p className="text-[15px] font-semibold">
        Score: {ten}/10
        {score.first !== undefined && (
          <span className="ml-2 text-[13px] font-normal text-muted">
            First try: {score.first}/10
          </span>
        )}
      </p>
      <p>{debrief}</p>
      {score.helped && (
        <p className="text-card-body">
          Since you needed help on this one, it’s capped at 4 for now. Drill it again later to raise
          it.
        </p>
      )}
      {missed.length > 0 && (
        <div>
          <p className="font-semibold">What you missed</p>
          <ul className="mt-1.5 list-disc space-y-1 pl-5 marker:text-icon-muted">
            {missed.map((m) => (
              <li key={m}>{m}</li>
            ))}
          </ul>
        </div>
      )}
      {ten < 10 && (
        <div>
          <p>A stronger version would sound like:</p>
          <AnswerText
            text={ideal}
            className="mt-2 border-l-[3px] border-card-border-hover pl-4 text-ink"
          />
        </div>
      )}
      <div>
        <p className="font-semibold">What do you want to do next?</p>
        <div className="mt-2 grid gap-2">
          {next.map((o) => (
            <button
              key={o.label}
              type="button"
              onClick={o.onClick}
              className="flex flex-col items-start justify-start rounded-lg border border-card-border-hover px-3 py-2.5 text-left transition-colors hover:bg-row"
            >
              <span className="block text-[13.5px] font-medium">{o.label}</span>
              <span className="mt-0.5 block text-[12.5px] leading-snug text-card-body">
                {o.detail}
              </span>
            </button>
          ))}
        </div>
      </div>
      {score.by === 'rules' && (
        <p className="text-[11px] text-muted">
          Scored without AI (it isn’t set up here), by checking for each key point’s main terms, so
          wording matters more than it would with a real interviewer.
        </p>
      )}
    </section>
  )
}
