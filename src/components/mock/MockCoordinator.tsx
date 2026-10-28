import { Keyboard, ListChecks, SlidersHorizontal } from 'lucide-react'
import { useEffect, useEffectEvent, useLayoutEffect, useRef, useState } from 'react'
import { CHAPTERS, chaptersFor, ROLES, type Chapter, type Role } from '@/data/curriculum'
import { TIER_LABEL } from '@/data/questionMeta'
import { yourList } from '@/data/relevance'
import {
  BEHAVIORAL,
  DEFAULT_SETUP,
  DIFFICULTIES,
  FORMATS,
  LENGTHS,
  listSetup,
  MAX_COUNT,
  shapeOf,
  setupSentence,
  sourceQuestions,
  SOURCES,
  startMock,
  type MockSetup,
  type Source,
} from '@/data/mock'
import {
  progressWriteGuard,
  saveMock,
  useProgress,
  type MockList,
  type SetupTurn,
} from '@/data/progress'
import { aiCoordinator } from '@/lib/interviewAI'
import { useRole } from '@/lib/role'
import { historyState, navigate } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { AIComposer, Typing, useConversationVoice } from '../shared/AIComposer'
import { Breadcrumb } from '../shared/Breadcrumb'
import { ModeLabel } from '../coach/ModePicker'
import { QuestionCard, type CardOption } from './QuestionCard'
import { suggestionsFor, type Suggestion } from './suggestions'

// The interview coordinator (docs/MOCK_INTERVIEW_AGENT.md): a full-screen chat that sets up a mock
// interview, then becomes the interview. One setup, five settings (role, what to practice,
// difficulty, length, where the questions come from). "Start a mock interview" fills them in by
// asking, one question at a time, in a card docked above the composer (not the role: it comes from
// the app's setting, and can be changed through Adjust setup or by saying so); a suggested interview
// arrives with them filled in and goes straight to "Ready to begin?". Clicking an option moves on
// instantly; anything the student says in their own words goes to the AI, which turns it into
// changes to the setup. The app always decides what to ask next. The role here is for this
// interview only; it doesn't change the app's "Preparing for" setting.

type Step = 'role' | 'mix' | 'topics' | 'difficulty' | 'confirm' | 'adjust' | 'length' | 'source'
type Setting = 'role' | 'mix' | 'topics' | 'difficulty'
type Practice = 'full' | 'technical' | 'behavioral' | 'topics'

const QUESTION: Record<Step, string> = {
  role: 'What role are you interviewing for?',
  mix: 'What kind of interview would you like to run?',
  topics: 'Which topics should I focus on?',
  difficulty: 'How challenging should I make it?',
  confirm: 'Ready to begin?',
  adjust: 'What do you want to change?',
  length: 'How long should it be?',
  source: 'Where should the questions come from?',
}
// A line after some questions: a recommendation, or how to answer.
const AFTER: Partial<Record<Step, string>> = {
  topics: 'Pick as many as you like.',
  difficulty:
    'I’d recommend Adaptive: it starts at a typical first-round level and gets harder or easier depending on how you answer.',
}

const PRACTICE: { id: Practice; label: string; detail: string }[] = [
  {
    id: 'full',
    label: 'Full interview',
    detail: 'Behavioral and technical, like the real thing',
  },
  {
    id: 'technical',
    label: 'Technical-heavy',
    detail: 'Accounting, valuation, M&A, LBOs and more',
  },
  { id: 'behavioral', label: 'Behavioral-heavy', detail: 'Your story, motivation and judgment' },
  {
    id: 'topics',
    label: 'Focus on specific topics',
    detail: 'Technical questions on topics you pick',
  },
]
const ADJUST: { id: Step | 'none'; label: string }[] = [
  { id: 'role', label: 'Role' },
  { id: 'mix', label: 'What to practice' },
  { id: 'difficulty', label: 'Difficulty' },
  { id: 'length', label: 'Length' },
  { id: 'source', label: 'Where the questions come from' },
  { id: 'none', label: 'Nothing, it’s fine as is' },
]
const SOURCE_LABEL: Record<Source, string> = {
  all: 'Your list',
  'needs-work': 'What needs work',
  starred: 'Starred',
  'not-tried': 'Not tried yet',
}

// A Coffee chat or Resume story is a fixed script, and a suggested interview's card remembers its
// result: change any setting and it's a standard interview of your own. A fixed list of questions
// stays through a change of difficulty, but not of what is asked or how many: that is a standard
// interview too.
const SIZE = ['mix', 'topics', 'length', 'source', 'count', 'whole'] as const
const same = (a: MockSetup, b: MockSetup, keys: readonly (keyof MockSetup)[]) =>
  keys.every((k) => JSON.stringify(a[k]) === JSON.stringify(b[k]))
const edited = (s: MockSetup, was: MockSetup) => {
  if (same(s, was, [...SIZE, 'difficulty'])) return s
  const own = { ...s }
  delete own.format
  delete own.from
  if (!same(s, was, SIZE)) {
    delete own.list
    // "All 6 questions" was the list's
    if (was.list && own.source === 'all') {
      delete own.count
      delete own.whole
    }
  }
  return own
}

const technicalTopics = (role: Role) => chaptersFor(role).filter((c) => c !== BEHAVIORAL)

// The next thing to ask: the first setting not decided yet, then the confirmation.
function nextStep(filled: Set<Setting>, targeting: boolean): Step {
  if (!filled.has('role')) return 'role'
  if (!filled.has('mix')) return 'mix'
  if (targeting && !filled.has('topics')) return 'topics'
  if (!filled.has('difficulty')) return 'difficulty'
  return 'confirm'
}

const FEEDBACK = 'I’ll hold all feedback until the end, like a real interviewer.'

// When a list holds fewer questions than the interview asks, what fills the rest.
function topUp(setup: MockSetup, role: Role, available: number | null) {
  const needed = shapeOf(setup).rounds * shapeOf(setup).perRound
  return available !== null && available > 0 && available < needed
    ? ` ${SOURCES[setup.source].label} has ${available} ${available === 1 ? 'question' : 'questions'}; the rest will come from your ${role} list.`
    : ''
}

// What the confirmation says: the whole setup, and anything to know about the questions.
function confirmation(setup: MockSetup, role: Role, available: number | null) {
  return `Here’s your interview: ${setupSentence(setup, role)}.${topUp(setup, role, available)} ${FEEDBACK}`
}

// A suggested interview's opening line: what it is in its own words, and how long and how hard.
function pickedLine(x: Suggestion, role: Role, available: number | null) {
  const n = x.setup.count ?? shapeOf(x.setup).perRound
  const size = x.setup.whole ? `all ${n}` : x.setup.format ? `${n}` : `about ${n}`
  // A format runs a fixed script at a set pace, so it has no difficulty to name
  const pace = x.setup.format
    ? `, about ${FORMATS[x.setup.format].seconds} seconds an answer`
    : ` at ${DIFFICULTIES[x.setup.difficulty].label.toLowerCase()} difficulty`
  return [
    `Here’s your interview: ${x.title}. ${x.detail}`,
    x.note,
    `It’s ${size} ${n === 1 ? 'question' : 'questions'} (${x.time})${pace}.${topUp(x.setup, role, available)}`,
    FEEDBACK,
  ]
    .filter(Boolean)
    .join(' ')
}

export function MockCoordinator({
  start,
  list,
  message,
  voice,
  active = true,
}: {
  start: string | null
  // A fixed list of questions to ask: the setup opens on its confirmation, like a suggestion.
  list?: MockList
  // The student's first message, typed on the AI Coach start screen: sent as soon as it opens.
  message?: string
  // Voice asked for on the start screen: the setup opens in voice.
  voice?: boolean
  active?: boolean
}) {
  const activeRef = useRef(active)
  const progress = useProgress()
  const appRole = useRole()
  const lists = { drills: progress.drills, starred: progress.starred }
  const suggestion = start
    ? suggestionsFor(
        appRole,
        (s) => sourceQuestions(s, appRole, lists).length,
        progress.drills,
      ).find((x) => x.id === start)
    : undefined

  const ready = suggestion?.setup ?? (list && listSetup(list))
  const [role, setRole] = useState<Role>(appRole)
  const [setup, setSetup] = useState<MockSetup>(ready ?? DEFAULT_SETUP)
  const [filled, setFilled] = useState<Set<Setting>>(
    () => new Set(ready ? ['role', 'mix', 'topics', 'difficulty'] : ['role']),
  )
  const [targeting, setTargeting] = useState(false)
  const [step, setStep] = useState<Step>(ready ? 'confirm' : 'mix')
  const [picked, setPicked] = useState<Chapter[]>([])
  const [busy, setBusy] = useState(false)
  const busyRef = useRef(false)
  const count = (s: Source, r: Role = role) => sourceQuestions(s, r, lists).length
  const available = (s: MockSetup) => (s.source === 'all' ? null : count(s.source))

  const [turns, setTurns] = useState<SetupTurn[]>(() =>
    suggestion
      ? [
          {
            from: 'agent',
            text: pickedLine(suggestion, appRole, available(suggestion.setup)),
            bold: QUESTION.confirm,
          },
        ]
      : ready
        ? [{ from: 'agent', text: confirmation(ready, appRole, null), bold: QUESTION.confirm }]
        : [
            {
              from: 'agent',
              text: `Let’s set up your ${appRole} mock interview.`,
              bold: QUESTION.mix,
            },
          ],
  )

  const savedTurns = useRef({ valid: progressWriteGuard(), first: 0 })
  const currentTurns = () => {
    if (!savedTurns.current.valid())
      savedTurns.current = { valid: progressWriteGuard(), first: turns.length }
    return turns.slice(savedTurns.current.first)
  }
  const [text, setText] = useState('')
  // On a phone the open choice card replaces the composer; "Type instead" swaps them.
  const [ownWords, setOwnWords] = useState(false)
  const inputRef = useRef<HTMLTextAreaElement>(null)
  const lastAgent = [...turns].reverse().find((turn) => turn.from === 'agent')
  const audio = useConversationVoice(
    text,
    setText,
    lastAgent?.from === 'agent'
      ? [lastAgent.text, lastAgent.bold, lastAgent.after].filter(Boolean).join(' ')
      : '',
    active,
  )
  const speech = audio.speech
  const dictating = speech.listening
  const transcriptRef = useRef<HTMLElement>(null)
  const stageRef = useRef<HTMLDivElement>(null)
  const dockRef = useRef<HTMLDivElement>(null)
  const pause = useEffectEvent(() => {
    if (speech.listening) setText(speech.transcript)
    void speech.stop() // its last words still land in the field (useConversationVoice)
  })
  useLayoutEffect(() => {
    activeRef.current = active
    // oxlint-disable-next-line react/set-state-in-effect -- stops the mic (an external system) as the screen goes inactive, keeping what was heard
    if (!active) pause()
    return () => {
      activeRef.current = false
    }
  }, [active])
  useEffect(() => {
    const transcript = transcriptRef.current
    if (transcript) transcript.scrollTop = transcript.scrollHeight
    // Where the stage itself scrolls (a phone, or 200% zoom), bring the open card into view: all of
    // it when it fits, otherwise from its question down, below the breadcrumb pinned over it.
    const stage = stageRef.current,
      dock = dockRef.current
    const bar = stage?.querySelector('nav')?.offsetHeight ?? 0
    if (stage && dock)
      stage.scrollTop =
        dock.offsetHeight <= stage.clientHeight - bar
          ? stage.scrollHeight
          : stage.scrollTop +
            dock.getBoundingClientRect().top -
            stage.getBoundingClientRect().top -
            bar
  }, [turns.length, busy, step])

  // Ask a question: the agent's line, then the question, and open its card.
  const ask = (next: Step, line: string, s = setup, r = role): SetupTurn => {
    setStep(next)
    if (next === 'topics') setPicked(s.topics.length ? s.topics : [])
    return next === 'confirm'
      ? {
          from: 'agent',
          text: `${line ? `${line} ` : ''}${confirmation(s, r, available(s))}`,
          bold: QUESTION.confirm,
        }
      : { from: 'agent', text: line || undefined, bold: QUESTION[next], after: AFTER[next] }
  }

  const answered = (answer: string, skipped?: boolean): SetupTurn => ({
    from: 'answered',
    question: QUESTION[step],
    answer,
    skipped,
  })

  // After a setting is decided: on to the next one, or back to the confirmation when adjusting.
  const decide = (
    patch: Partial<MockSetup>,
    setting: Setting | null,
    line: string,
    opts: { role?: Role; targeting?: boolean; answer: SetupTurn },
  ) => {
    const s = edited({ ...setup, ...patch }, setup)
    const r = opts.role ?? role
    const t = opts.targeting ?? targeting
    const f = new Set(filled)
    if (setting) f.add(setting)
    setSetup(s)
    setRole(r)
    setTargeting(t)
    setFilled(f)
    // Choosing topics comes right after "Target a topic", even when adjusting.
    const next = t && !s.topics.length ? 'topics' : nextStep(f, t)
    const q = ask(next, line, s, r)
    setTurns((all) => [...all, opts.answer, q])
  }

  // Starting turns this screen into the interview (Back from it returns to Mock Interviews).
  const begin = (answer: SetupTurn | null, s = setup, r = role) => {
    if (!activeRef.current) return
    const m = startMock(s, r, lists)
    m.setupTurns = [...currentTurns(), ...(answer ? [answer] : [])]
    saveMock(m)
    navigate(`${PAGE_PATH['mock-interviews']}/${m.id}`, { replace: true })
  }

  const pick = (o: CardOption) => {
    const answer = answered(o.label)
    if (step === 'role') return decide({}, 'role', `${o.id} it is.`, { role: o.id as Role, answer })
    if (step === 'mix') {
      if (o.id === 'topics')
        return decide({ mix: 'technical', topics: [] }, 'mix', 'Got it.', {
          targeting: true,
          answer,
        })
      return decide({ mix: o.id as MockSetup['mix'], topics: [] }, 'mix', `${o.label}, got it.`, {
        targeting: false,
        answer,
      })
    }
    if (step === 'difficulty')
      return decide(
        { difficulty: o.id as MockSetup['difficulty'] },
        'difficulty',
        `${o.label} it is.`,
        {
          answer,
        },
      )
    if (step === 'length')
      return decide(
        { length: o.id as MockSetup['length'], count: undefined, whole: undefined },
        null,
        `${o.label}, got it.`,
        {
          answer,
        },
      )
    if (step === 'source')
      return decide(
        { source: o.id as Source, count: undefined, whole: undefined },
        null,
        `${o.label}, got it.`,
        {
          answer,
        },
      )
    if (step === 'confirm') {
      if (o.id === 'start') return begin(answer)
      const q = ask('adjust', '')
      return setTurns((all) => [...all, answer, q])
    }
    if (step === 'adjust') {
      const q = ask(o.id === 'none' ? 'confirm' : (o.id as Step), '')
      return setTurns((all) => [...all, answer, q])
    }
  }

  // Skip takes the step's default (the recommended option) and moves on.
  const skip = () => {
    if (step === 'role') return decide({}, 'role', '', { answer: answered(role, true) })
    if (step === 'mix')
      return decide({ mix: 'full', topics: [] }, 'mix', '', {
        targeting: false,
        answer: answered(PRACTICE[0].label, true),
      })
    if (step === 'difficulty')
      return decide({ difficulty: 'adaptive' }, 'difficulty', '', {
        answer: answered('Adaptive', true),
      })
    if (step === 'length')
      return decide({}, null, '', { answer: answered(LENGTHS[setup.length].label, true) })
    if (step === 'source')
      return decide({}, null, '', { answer: answered(SOURCE_LABEL[setup.source], true) })
  }

  const doneTopics = () =>
    decide({ topics: picked }, 'topics', `Focusing on ${picked.join(', ')}.`, {
      answer: answered(picked.join(', ')),
    })

  // In their own words, in the composer: the AI turns it into setup changes.
  const say = async (message: string) => {
    if (!activeRef.current || busyRef.current) return
    busyRef.current = true
    const history = currentTurns()
    const valid = savedTurns.current.valid
    const open = step
    setTurns((all) => [...all, { from: 'student', text: message }])
    setBusy(true)
    const ai = await aiCoordinator({
      message,
      answering: open && QUESTION[open],
      role,
      // The AI's request format has no list: only the rest of the setup goes.
      setup: { ...setup, list: undefined },
      roles: [...ROLES],
      topics: [...CHAPTERS].filter((c) => c !== BEHAVIORAL),
      lists: {
        'needs-work': count('needs-work'),
        starred: count('starred'),
        'not-tried': count('not-tried'),
      },
      history: history.flatMap((t) =>
        t.from === 'student'
          ? [{ from: 'student' as const, text: t.text }]
          : t.from === 'answered'
            ? [
                { from: 'coach' as const, text: t.question },
                { from: 'student' as const, text: t.answer },
              ]
            : [
                {
                  from: 'coach' as const,
                  text: [t.text, t.bold, t.after].filter(Boolean).join(' '),
                },
              ],
      ),
    })
    busyRef.current = false
    setBusy(false)
    if (!valid()) return
    if (!ai) {
      const q = ask(step, 'I couldn’t follow that. Pick an option, or try saying it another way.')
      setTurns((all) => [...all, q])
      return
    }
    // Apply what's valid, and mark those settings decided.
    const r =
      ai.role !== 'unchanged' && (ROLES as readonly string[]).includes(ai.role)
        ? (ai.role as Role)
        : role
    let s: MockSetup = { ...setup }
    const f = new Set(filled)
    let t = targeting
    if (r !== role) f.add('role')
    if (ai.mix !== 'unchanged') {
      s.mix = ai.mix as MockSetup['mix']
      f.add('mix')
      t = false
      if (!ai.topics_changed) s.topics = []
    }
    if (ai.topics_changed && s.mix !== 'behavioral') {
      s.topics = ai.topics.filter((x) => (CHAPTERS as readonly string[]).includes(x)) as Chapter[]
      if (s.topics.length) {
        if (s.mix === 'full') s.mix = 'technical'
        f.add('mix').add('topics')
        t = true
      }
    }
    if (ai.difficulty !== 'unchanged') {
      s.difficulty = ai.difficulty as MockSetup['difficulty']
      f.add('difficulty')
    }
    if (ai.length !== 'unchanged') {
      s.length = ai.length as MockSetup['length']
      s.count = undefined
      s.whole = undefined
    }
    if (ai.source !== 'unchanged') {
      const src = ai.source as Source
      if (src === 'all' || count(src, r) > 0) {
        s.source = src
        s.count = undefined
        s.whole = undefined
      }
    }
    if (s.source !== 'all' && ai.all_of_list) {
      s.count = Math.min(count(s.source, r), MAX_COUNT)
      s.whole = true
    }
    s = edited(s, setup)
    if (open === 'role' && !f.has('role')) f.add('role')
    setRole(r)
    setSetup(s)
    setFilled(f)
    setTargeting(t)
    const line = [ai.reply, ai.note].filter(Boolean).join(' ')
    const ready = nextStep(f, t)
    if (activeRef.current && ai.start && ready === 'confirm') return begin(null, s, r)
    // Adjusting one setting goes back to the confirmation once it's answered.
    const next =
      t && !s.topics.length
        ? 'topics'
        : open === 'length' || open === 'source' || open === 'adjust'
          ? 'confirm'
          : ready
    const q = ask(next, line, s, r)
    setTurns((all) => [...all, q])
  }

  const sendFirst = useEffectEvent(() => {
    if (message) say(message)
  })
  const sentFirst = useRef(false)
  useEffect(() => {
    if (sentFirst.current) return
    sentFirst.current = true
    sendFirst()
  }, [])
  // Voice asked for on the start screen comes on as the setup opens, and leaves the history entry
  // (keeping the rest), so a reload or Back doesn't open the mic without a click. With the first
  // message still unanswered it waits for the reply; otherwise it reads the latest line, then
  // listens.
  const startVoice = useEffectEvent(() => {
    if (!voice || !activeRef.current) return
    window.history.replaceState({ ...historyState(), voice: undefined }, '')
    audio.onVoice(!!message && turns.length === 1)
  })
  useEffect(() => startVoice(), [voice])

  const send = () => {
    const message = (dictating ? speech.transcript : text).trim()
    if (!activeRef.current || !message || busy) return
    audio.beforeSend()
    setText('')
    setOwnWords(false)
    say(message)
  }

  // The open question's card stays (dimmed) while the coordinator replies; a new question remounts it.
  const card = cardFor()
  function cardFor() {
    const options: CardOption[] =
      step === 'role'
        ? [appRole, ...ROLES.filter((r) => r !== appRole)].map((r) => ({
            id: r,
            label: r,
            tag: r === appRole ? '(your current role)' : undefined,
          }))
        : step === 'mix'
          ? PRACTICE
          : step === 'topics'
            ? technicalTopics(role).map((c) => {
                // How much of the role's list the topic holds, as the Question Bank and Report
                // Card count it.
                const n = yourList(role).find((t) => t.topic === c)?.always.length ?? 0
                return {
                  id: c,
                  label: c,
                  tag: n ? `(${n} ${TIER_LABEL.always.label.toLowerCase()})` : undefined,
                }
              })
            : step === 'difficulty'
              ? (['adaptive', 'standard', 'advanced'] as const).map((d) => ({
                  id: d,
                  label: DIFFICULTIES[d].label,
                  detail: DIFFICULTIES[d].detail,
                  tag: d === 'adaptive' ? '(recommended)' : undefined,
                }))
              : step === 'confirm'
                ? [
                    { id: 'start', label: 'Start interview' },
                    { id: 'adjust', label: 'Adjust setup' },
                  ]
                : step === 'adjust'
                  ? ADJUST
                  : step === 'length'
                    ? Object.entries(LENGTHS).map(([id, l]) => ({
                        id,
                        label: l.label,
                        detail: l.detail,
                      }))
                    : (Object.keys(SOURCES) as Source[]).map((src) => {
                        const n = src === 'all' ? null : count(src)
                        return {
                          id: src,
                          label: SOURCE_LABEL[src],
                          detail:
                            n === null
                              ? `The questions that matter most for ${role}`
                              : `${n} ${n === 1 ? 'question' : 'questions'}`,
                          disabled: n === 0 ? SOURCES[src].empty : undefined,
                        }
                      })
    return (
      <QuestionCard
        active={active}
        busy={busy}
        key={`${turns.findLastIndex((t) => t.from === 'agent')}-${step}`}
        title={QUESTION[step]}
        options={options}
        multi={
          step === 'topics'
            ? {
                selected: picked,
                onToggle: (id) =>
                  setPicked((p) =>
                    p.includes(id as Chapter) ? p.filter((x) => x !== id) : [...p, id as Chapter],
                  ),
                onDone: doneTopics,
              }
            : undefined
        }
        onPick={pick}
        onOther={() => {
          // On a phone the composer is behind the card, so it swaps in first.
          setOwnWords(true)
          requestAnimationFrame(() => inputRef.current?.focus())
        }}
        onSkip={step === 'confirm' || step === 'adjust' ? undefined : skip}
      />
    )
  }

  return (
    <div
      ref={stageRef}
      className="mock-stage mock-setup mx-auto flex min-h-0 max-w-[820px] flex-col pt-3"
    >
      <Breadcrumb mode="mock" current="Setup" />
      <h1 className="sr-only">Set up a mock interview</h1>

      <section
        ref={transcriptRef}
        aria-label="Set up a mock interview"
        aria-live="polite"
        className="mock-transcript min-h-0 flex-1 space-y-5 overflow-y-auto pt-6 pb-6"
      >
        <SetupThread turns={turns} />
        {busy && <Typing label="Setting it up">Setting up your {role} interview</Typing>}
      </section>

      <div
        ref={dockRef}
        className="mock-dock shrink-0 bg-page pt-2 pb-4"
        data-card={card ? true : undefined}
        data-own-words={ownWords || audio.voiceActive || dictating || undefined}
      >
        {card}
        {card && (
          <button
            type="button"
            className="mock-dock-switch"
            aria-expanded={ownWords}
            onClick={() => {
              setOwnWords(!ownWords)
              // Focus follows the swap: into the composer, or back to the first choice.
              requestAnimationFrame(() =>
                ownWords
                  ? dockRef.current
                      ?.querySelector<HTMLElement>('[role="dialog"] button:not(:disabled)')
                      ?.focus()
                  : inputRef.current?.focus(),
              )
            }}
          >
            {ownWords ? (
              <ListChecks size={16} strokeWidth={1.75} aria-hidden="true" />
            ) : (
              <Keyboard size={16} strokeWidth={1.75} aria-hidden="true" />
            )}
            {ownWords ? 'Show choices' : 'Type instead'}
          </button>
        )}
        <AIComposer
          inputRef={inputRef}
          label="Message the coordinator"
          placeholder="Describe the mock you want"
          value={dictating ? speech.transcript : text}
          onSend={send}
          busy={busy}
          disabled={!active}
          dictating={dictating}
          error={speech.error}
          {...audio}
          actions={[
            {
              icon: SlidersHorizontal,
              label: 'Adjust interview setup',
              onClick: () => setTurns((all) => [...all, ask('adjust', '')]),
            },
          ]}
          mode={<ModeLabel mode="mock" />}
        />
      </div>
    </div>
  )
}

// The setup conversation: the student's messages, the coordinator's (a line, then a note), and each
// question answered from its card. A question itself shows only in its card (and, once answered,
// with its answer), so it's never on screen twice; voice and the AI still get it from the turn.
export function SetupThread({ turns }: { turns: SetupTurn[] }) {
  return (
    <>
      {turns.map((t, i) =>
        t.from === 'student' ? (
          <div key={i} className="flex justify-end">
            <p className="wsp-conversation-message" data-speaker="student">
              {t.text}
            </p>
          </div>
        ) : t.from === 'answered' ? (
          <div key={i} className="rounded-xl border border-card-border-hover px-4 py-3">
            <p className="text-[13px] text-muted">{t.question}</p>
            <p className="mt-0.5 text-[15px] text-ink-strong">
              {t.skipped ? `Skipped: ${t.answer}` : t.answer}
            </p>
          </div>
        ) : t.text || t.after ? (
          <div key={i} className="space-y-2">
            {[t.text, t.after].filter(Boolean).map((line, j) => (
              <p key={j} className="wsp-conversation-message" data-speaker="coach">
                {line}
              </p>
            ))}
          </div>
        ) : null,
      )}
    </>
  )
}
