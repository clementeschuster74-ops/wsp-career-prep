import { ArrowRight, ArrowUpRight, BookOpen, Lightbulb, RotateCcw, X } from 'lucide-react'
import { bandLabel } from '@/data/questionMeta'
import { lazy, Suspense, useEffect, useEffectEvent, useId, useRef, useState } from 'react'
import {
  coachTurn,
  explainFromKeyPoints,
  hintsFor,
  pickWording,
  markHelped,
  markHinted,
  NO_MORE_HINTS,
  qualityOf,
  RETRY_COACHING,
  WHOLE_ANSWER,
  scoreAnswer,
  scoreFromAI,
  outOf10,
  wantsHint,
  wantsRetry,
  type DrillScore,
} from '@/data/drill'
import { conceptRecords } from '@/data/focus'
import {
  drillHistory,
  newConversation,
  progressWriteGuard,
  recordDrill,
  recordSessionConcept,
  saveConversation,
  useProgress,
} from '@/data/progress'
import type { Question } from '@/data/questions'
import { TUTOR_OFFLINE, findLesson } from '@/data/sessions'
import { syllabusWithGoals } from '@/data/goals'
import { aiSession } from '@/lib/sessionAI'
import { aiAttempt, aiChat, aiExplain } from '@/lib/drillAI'
import { followWriting, useWriting } from '@/lib/useWriting'
import { smooth } from '@/lib/motion'
import { speechSupported, useSpeech, useVoice } from '@/lib/speech'
import { cn } from '@/lib/utils'
import { brandButton, quietButton, secondaryButton } from '@/components/shared/buttons'
import { useComposerDraft } from '@/lib/composerDraft'
import { AIComposer, Typing, attachQuestion } from '../shared/AIComposer'
import { CoachMark } from '../shared/CoachMark'
import { AnswerText } from './AnswerText'
import { Tooltip } from './MetaIcons'
import { VoiceView, type VoicePhase } from '../shared/VoiceView'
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
      // How many hints they've had on this go (any caps it at Almost There).
      hints?: number
      // They answered while the question's answer was on screen: helped, like being taught.
      peeked?: boolean
      first?: DrillScore
    }
  | { kind: 'done'; score: DrillScore; drift: number }
  // Switched in place to the question's study session; `current` is the concept being taught.
  | { kind: 'study'; current: string | null }

// A message before it gets its id (Omit applied to each kind of message).
type NewMsg = Msg extends infer M ? (M extends Msg ? Omit<M, 'id'> : never) : never

let nextId = 0

export function DrillPanel({
  question: base,
  startMode,
  answerShown = false,
  onClose,
  onOpenInCoach,
  onNext,
  onSwitchQuestion,
}: {
  question: Question
  startMode: DrillMode
  // The question's answer is on screen beside the drill: an answer sent now counts as helped.
  answerShown?: boolean
  onClose: () => void
  // Takes this question to the AI Coach for an open conversation about it (the header's link).
  onOpenInCoach?: () => void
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
    // oxlint-disable-next-line react/set-state-in-effect -- copies the speech recognizer's transcript (an external system) into the draft
    rememberDictation()
  }, [speech.transcript, speech.error, dictating])

  const add = (...ms: NewMsg[]) =>
    setMessages((prev) => [...prev, ...ms.map((m) => ({ ...m, id: ++nextId }) as Msg)])

  // One student turn, from any mode. Returns what the interviewer says next, and whether the
  // drill just finished (results are for reading, so voice mode steps aside for them).
  // The conversation so far as plain turns, for the AI's context.
  const history = (messageStart = 0) =>
    messages.slice(messageStart).map((m) => ({
      from: m.from === 'student' ? ('student' as const) : ('coach' as const),
      text: m.text,
    }))

  // One student turn, from any mode. AI scores and replies when it's set up; otherwise the local
  // rules do. Returns what the interviewer says next, and whether the drill just finished (results
  // are for reading, so voice mode steps aside for them).
  const [busy, setBusy] = useState(false)
  const writing = useWriting()
  const respond = async (text: string): Promise<{ say: string; finished?: boolean } | null> => {
    const renewed = studyConvo && !studyConvo.allowed()
    const convo = renewed ? startStudyConversation(messages.length) : studyConvo
    const questionAllowed = progressWriteGuard(base.id)
    const allowed = () => questionAllowed() && (!convo || convo.allowed())
    if (!allowed()) return null
    if (renewed && stage.kind === 'study') setStage({ kind: 'study', current: null })
    add({ from: 'student', text })
    setBusy(true)
    try {
      if (stage.kind === 'answer' && wantsHint(text)) return hint()
      if (stage.kind === 'answer') {
        const peeked = stage.peeked || answerShown
        const final = stage.attempt === 2 || !!stage.helped
        const ai = await aiAttempt(
          x,
          {
            attempt: stage.attempt,
            final,
            helped: !!stage.helped,
            nudged: !!stage.nudged,
            history: history(convo?.messageStart),
            answer: text,
          },
          undefined,
          // A second non-answer is taught instead, so that reply would be shown and then dropped.
          stage.reasked && !stage.helped ? undefined : writing.onText,
        )
        // What was written becomes a message below; anything still to come starts from the mark.
        writing.end()
        if (!allowed()) return null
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
          const taught =
            (await aiExplain(x, history(convo?.messageStart), writing.onText))?.explanation ||
            explainFromKeyPoints(x)
          if (!allowed()) return null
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
          setStage({
            kind: 'answer',
            attempt: 2,
            reasked: stage.reasked,
            hints: stage.hints,
            peeked,
            first: score,
          })
          return { say: coaching }
        }

        if (stage.first)
          score = {
            ...score,
            first: outOf10(
              stage.first.points.map((p) => p.result),
              false,
              stage.first.delivery?.result,
            ),
          }
        // Taught it, or answered with the answer on screen: helped. A hint: Almost There at best.
        if (stage.helped || peeked) score = markHelped(score)
        else if (stage.hints) score = markHinted(score)
        recordDrill(
          x.id,
          {
            verdict: score.verdict,
            points: score.points.map((p) => p.result),
            helped: score.helped,
            hinted: score.hinted,
            takeaway: score.takeaway,
            delivery: score.delivery?.result,
          },
          asked,
        )
        const close =
          (fromAI && ai.reply) ||
          (stage.helped || peeked
            ? 'Good, that’s the answer in your own words.'
            : 'Here’s how you did.')
        add({ from: 'result', score, text: close })
        setStage({ kind: 'done', score, drift: 0 })
        return { say: close, finished: true }
      }
      if (stage.kind === 'done') {
        // Asking to try again, or drifting off the question a second time, gets the app's own
        // line: the reply is written out only when it is what will be said.
        const written = stage.drift < 1 && !wantsRetry(text)
        const ai = await aiChat(
          x,
          stage.score.points,
          history(convo?.messageStart),
          text,
          written ? writing.onText : undefined,
        )
        if (!allowed()) return null
        const retry = ai ? ai.wants_retry : wantsRetry(text)
        if (retry) {
          // A request only the AI recognised was answered in its own words, already written out:
          // they stay, and the question follows.
          const again = written && ai?.reply ? `${ai.reply} ${x.q}` : `Sure. From the top: ${x.q}`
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
      const reply = await studyTurn(
        text,
        renewed ? null : stage.current,
        allowed,
        convo?.messageStart,
      )
      if (!allowed()) return null
      const say = reply?.reply || TUTOR_OFFLINE
      add({ from: 'coach', text: say })
      if (reply) setStage({ kind: 'study', current: reply.current })
      return { say }
    } finally {
      writing.end()
      setBusy(false)
    }
  }

  // ---- Study session, in place: the drill switches to the question's study session right here,
  // the conversation so far staying above. It's the same tutor as the session page
  // (server/session.ts), tracking concepts and saving progress, and it opens knowing this
  // drill and the student's record on the session's concepts.
  const progress = useProgress()
  const syllabus = lesson ? syllabusWithGoals(lesson.id) : []
  const studyStatus = Object.fromEntries(
    Object.entries((lesson && progress.sessions[lesson.id]) || {}).map(([id, v]) => [id, v.status]),
  )
  const studyTurn = async (
    text: string,
    current: string | null,
    allowed: () => boolean,
    messageStart = 0,
    onText = writing.onText,
  ) => {
    if (!lesson || !syllabus.length) return null
    const last = messages
      .slice(messageStart)
      .reverse()
      .find((m) => m.from === 'result')
    const turn = {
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
                last.score.delivery?.result,
                last.score.hinted,
              ),
              takeaway: last.score.takeaway ?? '',
            }
          : null,
      inline: true,
      history: history(messageStart),
      text,
    }
    const reply = await aiSession(turn, undefined, onText)
    if (!reply || !allowed()) return null
    for (const u of reply.updates) recordSessionConcept(lesson.id, u.concept, u.status)
    const marked = reply.updates.map((u) => u.concept)
    if (marked.length) setStudyCovered((c) => [...c, ...marked.filter((id) => !c.includes(id))])
    return reply
  }
  // Saved as one of the session's conversations (from this drill), drill exchange included, so it
  // can be reopened from the session page and continued there.
  const [studyConvo, setStudyConvo] = useState<{
    id: string
    startedAt: number
    allowed: () => boolean
    messageStart: number
  } | null>(null)
  const [studyCovered, setStudyCovered] = useState<string[]>([])
  const startStudyConversation = (messageStart: number) => {
    const convo = newConversation()
    const questionAllowed = progressWriteGuard(base.id)
    const conversationAllowed = progressWriteGuard(convo.id)
    const next = {
      ...convo,
      messageStart,
      allowed: () => questionAllowed() && conversationAllowed(),
    }
    setStudyConvo(next)
    if (messageStart !== studyConvo?.messageStart) {
      setStudyCovered([])
    }
    return next
  }
  const studyCurrent = stage.kind === 'study' ? stage.current : null
  useEffect(() => {
    if (!studyConvo || !lesson || !studyConvo.allowed()) return
    saveConversation({
      id: studyConvo.id,
      lessonId: lesson.id,
      startedAt: studyConvo.startedAt,
      origin: { kind: 'drill', number: base.number },
      // Earlier messages remain visible after a reset, but belong to the deleted conversation.
      messages: messages.slice(studyConvo.messageStart).map((m) => ({
        from: m.from === 'student' ? 'student' : 'coach',
        text: m.text,
      })),
      current: studyCurrent,
      covered: studyCovered,
    })
  }, [studyConvo, lesson, base.number, messages, studyCurrent, studyCovered])
  const becomeStudy = async () => {
    if (!lesson) return
    const { allowed, messageStart } = startStudyConversation(
      studyConvo && !studyConvo.allowed() ? messages.length : (studyConvo?.messageStart ?? 0),
    )
    setStage({ kind: 'study', current: null })
    setBusy(true)
    // Says first that this is one of the real study sessions, also under Study Sessions, started
    // here; the coach (or, without AI, a plain question) picks up from there.
    const lead = `OK, this question is covered in our ${lesson.title} study session. You can always find it under Study Sessions, but we'll start it right here.`
    const reply = await studyTurn('', null, allowed, messageStart, (soFar) =>
      writing.onText(soFar && `${lead} ${soFar}`),
    ).finally(() => {
      writing.end()
      setBusy(false)
    })
    if (!allowed()) return
    const say = `${lead} ${
      reply?.reply ||
      'Before we get into it, what do you already know about this, and which part feels least clear?'
    }`
    add({ from: 'coach', text: say })
    setStage({ kind: 'study', current: reply?.current ?? null })
    if (view === 'voice') ask(say)
  }
  const openStudy = lesson ? becomeStudy : undefined

  // ---- Hints (Get a hint, or "hint" typed or said): the next one built from the question's own
  // content (hintsFor), then that there are none left. Any hint caps this go at Almost There.
  const hints = hintsFor(base)
  const hint = () => {
    if (stage.kind !== 'answer') return { say: '' }
    const n = stage.hints ?? 0
    const line = hints[n] ?? NO_MORE_HINTS
    add({ from: 'coach', text: line })
    if (n < hints.length) setStage({ ...stage, hints: n + 1 })
    return { say: line }
  }
  // From the button: the interviewer stops, gives the hint (out loud when talking) and listens again
  const hintNow = () => {
    if (busy) return
    const { say } = hint()
    if (view === 'voice') ask(say)
    else inputRef.current?.focus({ preventScroll: true })
  }

  // ---- Voice mode. Mute turns off only the mic: the interviewer still speaks.
  // The interviewer's latest line, asked out loud and shown as a caption under the orb.
  const lastLine = [...messages]
    .reverse()
    .find((m) => m.from === 'coach' || m.from === 'handoff')?.text
  const ask = (text: string) => {
    if (!voiceLive.current) return
    const turn = ++playback.current
    speech.abort()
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
    if (!voiceLive.current || busy || phase === 'thinking' || (mutedRef.current && !typed)) return
    // A typed answer can arrive while the interviewer is still talking: cut the line off, so its
    // end doesn't open the mic while the interviewer is thinking.
    playback.current++
    voice.hush()
    setPhase('thinking')
    // The last words are transcribed first.
    const said = [(await speech.stop()).trim(), typed].filter(Boolean).join(' ')
    if (!voiceLive.current) return
    if (!said) return setPhase('missed')
    if (typed) setDraft('')
    const next = await respond(said)
    if (!next || !voiceLive.current) return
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
    if (mutedRef.current) void speech.stop()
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
    speech.abort()
    speech.setTranscript('')
    setDictating(false)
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
    speech.abort()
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
    speech.abort()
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
    if (dictating)
      // The last words are transcribed, then land in the box (the recorder shows it meanwhile).
      void speech.stop().then((text) => {
        setDraft(text)
        setDictating(false)
      })
    else {
      setDictating(true)
      speech.start(draft)
    }
  }
  const send = () => {
    if (dictating) {
      speech.abort()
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
    if (result) result.scrollIntoView({ block: 'start', behavior: smooth() })
    else if (messages.length > 1)
      endRef.current?.scrollIntoView({ block: 'nearest', behavior: smooth() })
  }, [messages.length, lastFrom])
  useEffect(() => {
    if (writing.soFar) followWriting(endRef.current)
  }, [writing.soFar])

  return (
    // The Coach's panel: a side panel from 1024px, full screen below. It fills the panel's height:
    // the header on top, the conversation scrolling between, the message box pinned at the bottom
    // above the home indicator.
    <section
      ref={rootRef}
      aria-label={stage.kind === 'study' ? 'Study session' : 'Drill'}
      className="flex min-h-0 flex-1 flex-col"
    >
      <div className="flex min-h-15 shrink-0 items-center gap-2.5 border-b border-card-border pr-2 pl-5">
        <CoachMark className="size-[22px] text-brand" />
        <h2 className="text-[15px] font-semibold text-ink-strong">Coach</h2>
        {/* The question's number, where the header has room for it */}
        <span className="text-[13px] whitespace-nowrap text-muted max-[359px]:hidden">
          {base.number}
        </span>
        <span className="flex-1" />
        {onOpenInCoach && (
          <Tooltip label="Open in AI Coach" side="bottom-end">
            <button
              type="button"
              aria-label="Open in AI Coach"
              onClick={() => {
                speech.abort()
                voice.hush()
                onOpenInCoach()
              }}
              className="flex size-11 shrink-0 items-center justify-center rounded-lg text-brand hover:bg-row"
            >
              <ArrowUpRight aria-hidden="true" className="size-[18px]" strokeWidth={2} />
            </button>
          </Tooltip>
        )}
        <button
          type="button"
          aria-label="Close Coach"
          title="Close"
          onClick={onClose}
          className="flex size-11 shrink-0 items-center justify-center rounded-lg text-icon-muted hover:bg-row hover:text-ink-strong"
        >
          <X className="size-[18px]" strokeWidth={2} />
        </button>
      </div>

      <div className="flex min-h-0 flex-1 flex-col overflow-y-auto overscroll-contain">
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
          <div
            className="mx-auto w-full max-w-3xl flex-1 space-y-4 px-6 pt-6 pb-4"
            aria-live="polite"
          >
            {messages.map((m) =>
              m.from === 'coach' ? (
                <p
                  key={m.id}
                  data-speaker="coach"
                  className={cn(
                    'wsp-conversation-message',
                    !writing.wrote(m.text) && arrived(m.id),
                  )}
                >
                  {m.text}
                </p>
              ) : m.from === 'student' ? (
                <div
                  key={m.id}
                  className={cn('flex justify-end', arrived(m.id))}
                  data-speaker="student"
                >
                  <p className="wsp-conversation-message" data-speaker="student">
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
                  framework={x.framework}
                  // Once the study stage has started, another click would only open a second conversation
                  onStudy={stage.kind === 'study' ? undefined : openStudy}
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
                  <p className="text-[15px] leading-[1.6] text-ink">{m.text}</p>
                  {lesson && stage.kind !== 'study' && (
                    <button
                      type="button"
                      onClick={openStudy}
                      className={cn(
                        brandButton,
                        'min-h-11 justify-start px-4 py-2 text-left whitespace-normal',
                      )}
                    >
                      Continue as study session: {lesson.title}
                    </button>
                  )}
                </div>
              ),
            )}
            {busy && <Typing label="Coach is thinking" soFar={writing.soFar} />}
            {/* Kept in view as the conversation grows */}
            <div ref={endRef} />
          </div>
        )}
      </div>

      {/* Pinned to the bottom of the panel; the same bar in chat and voice */}
      <div className="mx-auto w-full max-w-3xl shrink-0 px-4 pt-2 pb-[max(20px,env(safe-area-inset-bottom))]">
        {/* While answering, a nudge is one tap away (typing or saying "hint" works too) */}
        {stage.kind === 'answer' && (
          <button
            type="button"
            onClick={hintNow}
            disabled={busy}
            className={cn(quietButton, 'mb-1 min-h-11 px-3 text-[13px] disabled:opacity-50')}
          >
            <Lightbulb className="size-4" strokeWidth={2} aria-hidden="true" />
            Get a hint
          </button>
        )}
        <AIComposer
          inputRef={inputRef}
          label="Message"
          placeholder={stage.kind === 'answer' ? 'Type your answer…' : undefined}
          value={shown}
          onChange={(value) => {
            // Cancel puts the draft back: words still on their way must not overwrite it.
            if (dictating) {
              speech.abort()
              setDictating(false)
            }
            setDraft(value)
          }}
          onSend={view === 'voice' ? () => endTurn(draft.trim()) : send}
          busy={busy}
          dictating={dictating}
          transcribing={speech.transcribing}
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

// The scored result, written like a chat reply: the score, the coach's debrief, what was missed,
// how a stronger answer sounds, and what to do next.
function ResultCard({
  className,
  score,
  debrief,
  ideal,
  framework,
  onRetry,
  onStudy,
  onNext,
}: {
  className?: string
  score: DrillScore
  debrief: string
  ideal: string
  // The answer's order, shown when delivery fell short
  framework?: string[]
  onRetry: () => void
  onStudy?: () => void
  onNext?: () => void
}) {
  const points = score.points.map((p) => p.result)
  const ten = outOf10(points, score.helped, score.delivery?.result, score.hinted)
  const bulbId = useId()
  // What was missed: the AI's sentences, or (scored without AI) the key points that fell short.
  const missed = score.missed ?? score.points.filter((p) => p.result !== 'hit').map((p) => p.point)
  const next = [
    { label: 'Try again', icon: RotateCcw, onClick: onRetry },
    onStudy && { label: 'Study the concepts', icon: BookOpen, onClick: onStudy },
    onNext && { label: 'Next question', icon: ArrowRight, onClick: onNext },
  ].filter((o) => !!o)
  // Help or a hint caps the band: a bulb beside it, the rule in its tooltip
  const capped = score.helped
    ? 'Since you needed help on this one, it counts as Shaky for now. Drill it again later to raise it.'
    : score.hinted
      ? 'You used a hint, so the best this one can be is Almost There. Drill it again without one to nail it.'
      : null
  return (
    <section
      aria-label="Drill result"
      // Scrolled to the top of the conversation
      className={cn('scroll-mt-4 space-y-4 text-[14.5px] leading-[1.6] text-ink-strong', className)}
    >
      <p className="flex flex-wrap items-center gap-x-2 text-[15px] font-semibold">
        {bandLabel(ten)}
        {capped && (
          <Tooltip id={bulbId} label={capped} side="bottom" wrap>
            <span
              tabIndex={0}
              aria-describedby={bulbId}
              className="flex size-5 items-center justify-center rounded-md text-icon-muted"
            >
              <Lightbulb aria-hidden="true" className="size-4" strokeWidth={2} />
              <span className="sr-only">{score.helped ? 'Needed help' : 'Used a hint'}</span>
            </span>
          </Tooltip>
        )}
        {score.first !== undefined && (
          <span className="text-[13px] font-normal text-muted">
            First try: {bandLabel(score.first)}
          </span>
        )}
      </p>
      <p>{debrief}</p>
      {/* Content (the key points, below) and delivery: how the answer was built */}
      {score.delivery?.note && (
        <div>
          <p className="font-semibold">
            {score.delivery.result === 'pass' ? 'Well built' : 'How you built it'}
          </p>
          <p className="mt-1">{score.delivery.note}</p>
          {score.delivery.result === 'fail' && framework && framework.length > 0 && (
            <ol className="mt-2 space-y-1 border-l-[3px] border-card-border-hover pl-4 text-[13.5px] text-ink">
              {framework.map((step, i) => (
                <li key={step} className="flex gap-2">
                  <span className="shrink-0 font-medium text-muted">{i + 1}.</span>
                  {step}
                </li>
              ))}
            </ol>
          )}
        </div>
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
      <div className="flex gap-2">
        {next.map(({ label, icon: Icon, onClick }) => (
          <button
            key={label}
            type="button"
            onClick={onClick}
            className={cn(
              secondaryButton,
              'min-h-16 min-w-0 flex-1 flex-col gap-1.5 rounded-xl px-2 py-2.5 text-center text-[13px] leading-tight whitespace-normal',
            )}
          >
            <Icon aria-hidden="true" className="size-4" strokeWidth={2} />
            {label}
          </button>
        ))}
      </div>
      {score.by === 'rules' && (
        <p className="text-[13px] text-muted">
          Scored without AI, by each key point’s main terms, so wording matters more.
        </p>
      )}
    </section>
  )
}
