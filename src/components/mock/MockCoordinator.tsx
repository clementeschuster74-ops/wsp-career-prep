import { ArrowUp, ChevronLeft, Mic } from 'lucide-react'
import { useEffect, useEffectEvent, useLayoutEffect, useRef, useState } from 'react'
import { CHAPTERS, chaptersFor, ROLES, type Chapter, type Role } from '@/data/curriculum'
import { TIER_LABEL } from '@/data/questionMeta'
import { yourList } from '@/data/relevance'
import {
  BEHAVIORAL,
  DEFAULT_SETUP,
  DIFFICULTIES,
  LENGTHS,
  MAX_COUNT,
  shapeOf,
  setupSentence,
  sourceQuestions,
  SOURCES,
  startMock,
  type MockSetup,
  type Source,
} from '@/data/mock'
import { saveMock, useProgress, type SetupTurn } from '@/data/progress'
import { aiCoordinator } from '@/lib/interviewAI'
import { useRole } from '@/lib/role'
import { navigate } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { speechSupported, useSpeech } from '@/lib/speech'
import { cn } from '@/lib/utils'
import { QuestionCard, type CardOption } from './QuestionCard'
import { suggestionsFor, type Suggestion } from './suggestions'

// The interview coordinator (docs/MOCK_INTERVIEW_AGENT.md): a full-screen chat that sets up a mock
// interview, then becomes the interview. One setup, five settings (role, what to practice,
// difficulty, length, where the questions come from). "Start a mock interview" fills them in by
// asking, one question at a time, in a card docked above the composer (not the role: it comes from
// the app's setting, and can be changed through Adjust setup or by saying so); a suggested interview
// arrives with them filled in and goes straight to "Ready to begin?". Clicking an option moves on
// instantly; anything the student says in their own words goes to Claude, which turns it into
// changes to the setup. The app always decides what to ask next. The role here is for this
// interview only; it doesn't change the app's "Preparing for" setting.

export const START_PROMPT = 'Let’s set up a mock interview'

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
    label: 'Full Interview',
    detail: 'Behavioral and technical, like the real thing',
  },
  {
    id: 'technical',
    label: 'Technical-Heavy',
    detail: 'Accounting, valuation, M&A, LBOs and more',
  },
  { id: 'behavioral', label: 'Behavioral-Heavy', detail: 'Your story, motivation and judgment' },
  {
    id: 'topics',
    label: 'Focus on Specific Topics',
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

// A suggested interview's confirmation: what it is in its own words, and how long and how hard.
function pickedLine(x: Suggestion, role: Role, available: number | null) {
  const n = x.setup.count ?? shapeOf(x.setup).perRound
  const size = x.setup.whole ? `all ${n}` : `about ${n}`
  return [
    `You picked ${x.title}. ${x.detail}`,
    x.note,
    `It’s ${size} ${n === 1 ? 'question' : 'questions'} (${x.time}) at ${DIFFICULTIES[x.setup.difficulty].label.toLowerCase()} difficulty.${topUp(x.setup, role, available)}`,
    FEEDBACK,
  ]
    .filter(Boolean)
    .join(' ')
}

export function MockCoordinator({
  start,
  active = true,
}: {
  start: string | null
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

  const [role, setRole] = useState<Role>(appRole)
  const [setup, setSetup] = useState<MockSetup>(suggestion?.setup ?? DEFAULT_SETUP)
  const [filled, setFilled] = useState<Set<Setting>>(
    () => new Set(suggestion ? ['role', 'mix', 'topics', 'difficulty'] : ['role']),
  )
  const [targeting, setTargeting] = useState(false)
  const [step, setStep] = useState<Step>(suggestion ? 'confirm' : 'mix')
  const [picked, setPicked] = useState<Chapter[]>([])
  const [busy, setBusy] = useState(false)
  const count = (s: Source, r: Role = role) => sourceQuestions(s, r, lists).length
  const available = (s: MockSetup) => (s.source === 'all' ? null : count(s.source))

  const [turns, setTurns] = useState<SetupTurn[]>(() =>
    suggestion
      ? [
          { from: 'student', text: suggestion.prompt },
          {
            from: 'agent',
            text: pickedLine(suggestion, appRole, available(suggestion.setup)),
            bold: QUESTION.confirm,
          },
        ]
      : [
          { from: 'student', text: START_PROMPT },
          {
            from: 'agent',
            text: `Let’s set up your ${appRole} mock interview.`,
            bold: QUESTION.mix,
          },
        ],
  )

  const speech = useSpeech()
  const dictating = speech.listening
  const [text, setText] = useState('')
  const transcriptRef = useRef<HTMLElement>(null)
  const pause = useEffectEvent(() => {
    if (speech.listening) setText(speech.transcript)
    speech.stop()
  })
  useLayoutEffect(() => {
    activeRef.current = active
    if (!active) pause()
    return () => {
      activeRef.current = false
    }
  }, [active])
  useEffect(() => {
    const transcript = transcriptRef.current
    if (transcript) transcript.scrollTop = transcript.scrollHeight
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
    const s = { ...setup, ...patch }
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

  // In their own words (Something else, or the composer): Claude turns it into setup changes.
  const say = async (message: string, inCard: boolean) => {
    if (!activeRef.current || busy) return
    const open = step
    setTurns((all) => [...all, inCard ? answered(message) : { from: 'student', text: message }])
    setBusy(true)
    const ai = await aiCoordinator({
      message,
      answering: open && QUESTION[open],
      role,
      setup: { ...setup },
      roles: [...ROLES],
      topics: [...CHAPTERS].filter((c) => c !== BEHAVIORAL),
      lists: {
        'needs-work': count('needs-work'),
        starred: count('starred'),
        'not-tried': count('not-tried'),
      },
      history: turns.flatMap((t) =>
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
    setBusy(false)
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
    const s: MockSetup = { ...setup }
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

  // Starting turns this screen into the interview (Back from it returns to Mock Interviews).
  const begin = (answer: SetupTurn | null, s = setup, r = role) => {
    if (!activeRef.current) return
    const m = startMock(s, r, lists)
    m.setupTurns = [...turns, ...(answer ? [answer] : [])]
    saveMock(m)
    navigate(`${PAGE_PATH['mock-interviews']}/${m.id}`, { replace: true })
  }

  const send = () => {
    const message = (dictating ? speech.transcript : text).trim()
    if (!activeRef.current || !message || busy) return
    speech.stop()
    speech.setTranscript('')
    setText('')
    say(message, false)
  }

  const card = busy ? null : cardFor()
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
                const n = yourList(role).find((t) => t.topic === c)?.mustKnow.length ?? 0
                return {
                  id: c,
                  label: c,
                  tag: n ? `(${n} ${TIER_LABEL['must-know'].label.toLowerCase()})` : undefined,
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
        key={`${turns.length}-${step}`}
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
        onOther={(t) => say(t, true)}
        onSkip={step === 'confirm' || step === 'adjust' ? undefined : skip}
      />
    )
  }

  return (
    <div className="mock-stage mx-auto flex min-h-0 max-w-[820px] flex-col pt-3">
      <div className="flex h-[50px] shrink-0 items-center gap-3 pt-1">
        <button
          type="button"
          onClick={() => navigate(PAGE_PATH['mock-interviews'])}
          aria-label="Back to Mock Interviews"
          className="-ml-1 flex size-7 shrink-0 items-center justify-center rounded-md text-crumb hover:bg-row hover:text-ink-strong"
        >
          <ChevronLeft className="size-[18px]" strokeWidth={2} />
        </button>
        <p className="text-[12.5px] font-medium text-ink-strong">
          Mock interview
          <span className="font-normal text-muted"> · Setup</span>
        </p>
      </div>

      <section
        ref={transcriptRef}
        aria-label="Set up a mock interview"
        className="mock-transcript min-h-0 flex-1 space-y-5 overflow-y-auto pt-6 pb-6"
      >
        <SetupThread turns={turns} />
        {busy && (
          <p
            className="flex items-center gap-2 text-[13.5px] text-muted"
            aria-label="Setting it up"
          >
            Setting up your {role} interview
            <span className="flex gap-1">
              {[0, 150, 300].map((delay) => (
                <span
                  key={delay}
                  className="size-1.5 animate-bounce rounded-full bg-icon-muted"
                  style={{ animationDelay: `${delay}ms` }}
                />
              ))}
            </span>
          </p>
        )}
      </section>

      <div className="shrink-0 bg-page pt-2 pb-4">
        {card}
        {speech.error && <p className="mb-1.5 px-1 text-[12px] text-level-hard">{speech.error}</p>}
        <div className="ai-composer mock-composer flex items-end gap-3 px-3 py-2">
          <textarea
            aria-label="Message the coordinator"
            rows={1}
            value={dictating ? speech.transcript : text}
            readOnly={dictating}
            onChange={(e) => setText(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter' && !e.shiftKey) {
                e.preventDefault()
                send()
              }
            }}
            placeholder={dictating ? 'Listening…' : 'Or reply directly…'}
            className="[field-sizing:content] max-h-48 min-h-8 flex-1 resize-none bg-transparent px-1.5 py-1.5 text-[14.5px] leading-snug text-ink outline-none placeholder:text-placeholder"
          />
          {speechSupported && (
            <button
              type="button"
              aria-label={dictating ? 'Stop talking' : 'Say it out loud'}
              title={dictating ? 'Stop talking' : 'Say it out loud'}
              aria-pressed={dictating || undefined}
              onClick={() => {
                if (dictating) {
                  speech.stop()
                  setText(speech.transcript)
                } else speech.start(text)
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
          <button
            type="button"
            aria-label="Send"
            disabled={busy || !(dictating ? speech.transcript : text).trim()}
            onClick={send}
            className="flex size-8 shrink-0 items-center justify-center rounded-full bg-brand text-page hover:brightness-95 disabled:opacity-40"
          >
            <ArrowUp className="size-4" strokeWidth={2.25} />
          </button>
        </div>
      </div>
    </div>
  )
}

// The setup conversation: the student's messages, the coordinator's (a line, its question in
// bold, then a note), and each question answered from its card. Also shown above the interview.
export function SetupThread({ turns }: { turns: SetupTurn[] }) {
  return (
    <>
      {turns.map((t, i) =>
        t.from === 'student' ? (
          <div key={i} className="flex justify-end">
            <p className="max-w-[80%] rounded-lg bg-student px-4 py-2.5 text-[15px] leading-[1.45] whitespace-pre-line text-student-ink">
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
        ) : (
          <div key={i} className="space-y-2 text-[16px] leading-[1.55] text-ink-strong">
            {t.text && <p>{t.text}</p>}
            {(t.bold || t.after) && (
              <p>
                {t.bold && <span className="font-semibold">{t.bold}</span>}
                {t.after && ` ${t.after}`}
              </p>
            )}
          </div>
        ),
      )}
    </>
  )
}
