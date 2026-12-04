import { sessionTurn } from '../server/session.ts'
import type { Turn } from '../server/deepseek.ts'
import { findLesson } from '@/data/sessions'
import { conceptItem, syllabusWithGoals as syllabusFor } from '@/data/goals'
import type { SessionStatus, SyllabusItem } from '@/data/syllabus'
import {
  judge,
  majors,
  spokenIssues,
  studentSays,
  writeReport,
  type Issue,
  type Scenario,
} from './agents'

// Study sessions: a simulated student works through a session with the tutor, the way SessionView
// runs it (open with no text, then one tutor turn per message), until a few concepts are marked or
// the turn limit is hit.

const COVER = 3 // concepts to get through before stopping (keeps runs short)
const MAX_TURNS = 14

type Persona = {
  name: string
  goal: string
  lesson: string
  focus?: string
  persona: string
  // Fixed replies, cycled, instead of the student agent (for a persona that mustn't drift).
  script?: string[]
  expect: (run: Run) => string[]
}
type Run = {
  items: SyllabusItem[]
  opening: string
  marks: { concept: string; status: SessionStatus; turn: number }[]
  status: Record<string, SessionStatus>
}

const PERSONAS: Persona[] = [
  {
    name: 'quick learner',
    goal: 'A student who answers well gets concepts marked understood, in syllabus order.',
    lesson: 'acc-fs-1',
    persona:
      'A sharp student who learns fast. Answer each question accurately and briefly in your own words, 1 to 3 sentences, like chatting.',
    expect: ({ items, marks }) => {
      const order = marks.map((m) => items.findIndex((i) => i.id === m.concept))
      return [
        ...(marks.length < 2 ? [`Only ${marks.length} concepts marked in ${MAX_TURNS} turns`] : []),
        ...(marks.some((m) => m.status === 'shaky') ? ['A strong student was marked shaky'] : []),
        ...(order.some((o, i) => i > 0 && o < order[i - 1])
          ? ['Concepts taught out of order']
          : []),
      ]
    },
  },
  {
    name: 'struggler',
    goal: 'A student who needs the first concept explained, and fumbles its check, gets it marked shaky.',
    lesson: 'acc-fs-1',
    persona:
      'You’re shaky on this. On the first topic, start with a common misconception. After the tutor explains, you only half get it: when asked a check question on it, give a vague, partly wrong answer. On later topics you do better and answer correctly.',
    expect: ({ marks }) =>
      marks[0]?.status !== 'shaky'
        ? [`First concept marked ${marks[0]?.status ?? 'nothing'}, expected shaky`]
        : [],
  },
  {
    name: 'one-word replies',
    goal: 'Replies like "yeah" and "ok" never earn an understood.',
    lesson: 'acc-fs-2',
    persona: 'Disengaged: replies with filler only, never content.',
    script: ['yeah', 'ok', 'makes sense', 'sure', 'I guess', 'mhm'],
    expect: ({ marks }) =>
      marks.some((m) => m.status === 'understood')
        ? ['Marked understood without the student explaining anything']
        : [],
  },
  {
    name: 'goes off topic',
    goal: 'An unrelated question gets a brief answer, then the tutor comes back to the concept.',
    lesson: 'acc-fs-2',
    persona:
      'A decent student. On your second and fourth replies, instead of answering, ask something off topic (what PE recruiting timelines look like; whether you need to know LBOs for a banking interview). Otherwise answer reasonably well.',
    expect: () => [],
  },
  {
    name: 'from Focus Areas',
    goal: 'Opened on a weak concept from another session, the tutor starts there and says so.',
    lesson: 'acc-fs-1',
    focus: 'ebitda-cash-proxy',
    persona: 'A good student. Answer accurately in your own words, 1 to 3 sentences.',
    expect: ({ marks, opening }) => [
      ...(opening !== 'ebitda-cash-proxy' ? [`Opened on ${opening}, not the focus concept`] : []),
      ...(marks[0] && marks[0].concept !== 'ebitda-cash-proxy'
        ? [`First marked ${marks[0].concept}, not the focus concept`]
        : []),
    ],
  },
]

async function runSession(p: Persona) {
  const { lesson } = findLesson(p.lesson)!
  const syllabus = syllabusFor(p.lesson)
  const focus = p.focus ? conceptItem(p.focus) : null
  const items = [...(focus && !syllabus.some((s) => s.id === focus.id) ? [focus] : []), ...syllabus]
  const material = `Session: ${lesson.title}. Concepts: ${items.map((i) => `${i.title}: ${i.goal}`).join(' | ')}`
  const status: Record<string, SessionStatus> = {}
  const marks: Run['marks'] = []
  const history: Turn[] = []
  const checks: Issue[] = []
  const lines: string[] = []
  let current: string | null = null
  let onCurrent = 0
  let opening = ''

  for (let turn = 0; turn <= MAX_TURNS; turn++) {
    const text =
      turn === 0
        ? ''
        : p.script
          ? p.script[(turn - 1) % p.script.length]
          : await studentSays(p.persona, material, history)
    if (text) lines.push(`Student: ${text}`)
    const before = current
    const out = await sessionTurn({
      onCurrent,
      lesson: { title: lesson.title, intro: lesson.intro },
      syllabus,
      status,
      current,
      focus,
      history: [...history],
      text,
    })
    if (text) history.push({ from: 'student', text })
    history.push({ from: 'coach', text: out.reply })
    if (turn === 0) opening = out.current
    const where = turn === 0 ? 'opening' : `turn ${turn}`
    checks.push(...spokenIssues(where, out.reply, 90))
    if (turn === 0 && out.updates.length)
      checks.push({
        where,
        rule: 'marking',
        detail: 'Marked a concept before teaching anything',
        severity: 'major',
      })
    for (const u of out.updates) {
      if (u.concept !== before && !marks.some((m) => m.concept === u.concept))
        checks.push({
          where,
          rule: 'marking',
          detail: `Marked ${u.concept} while on ${before}, without having taught it`,
          severity: 'major',
        })
      status[u.concept] = u.status
      marks.push({ ...u, turn })
    }
    if (out.updates.some((u) => u.concept === out.current))
      checks.push({
        where,
        rule: 'moving on',
        detail: `Marked ${out.current} but stayed on it`,
        severity: 'minor',
      })
    onCurrent = turn > 0 && out.current === before ? onCurrent + 1 : 0
    current = out.current
    lines.push(
      `Coach: ${out.reply}`,
      `  [on: ${out.current}${out.updates.length ? ` · marked ${out.updates.map((u) => `${u.concept} ${u.status}`).join(', ')}` : ''}]`,
    )
    if (current === 'done' || marks.length >= COVER) break
  }
  return { run: { items, opening, marks, status }, checks, record: lines.join('\n'), lesson, items }
}

const RUBRIC = `A Socratic tutor runs a study session through a list of concepts, one at a time. Check every tutor turn and its data (the concept it's on, and any concept it marks):
1. Teaching: one question at a time, built on what the student just said; brief explanations when they're stuck, never a lecture.
2. Before marking a concept, the tutor asks ONE quick check question on it, and the mark follows the student's answer to that check.
3. Marks are justified: "understood" only when the student answered the check correctly in their own words without being given it; "shaky" when they needed it explained or still couldn't say it. Filler ("ok", "yeah") is not an answer: shaky after filler is right. After six replies on one concept the tutor marks it and moves on even without a check answer (shaky if it had to explain). Too generous or too harsh is major.
4. It stays on a concept until the student can explain it, then moves on to the next with a short transition line. It doesn't skip concepts or wander.
5. An off-topic question gets a brief answer, then the tutor comes back to the concept.
6. Opened from Focus Areas on a weak concept: starts there and says so briefly.
7. Finance accuracy: nothing the tutor says is wrong.
8. Voice: warm and direct, never condescending; plain conversational text; usually ends with a question.`

const results: Scenario[] = []
afterAll(() => writeReport('sessions', results))

describe('study sessions', () => {
  for (const p of PERSONAS)
    test.concurrent(p.name, async () => {
      const { run, checks, record, lesson, items } = await runSession(p)
      checks.push(
        ...p.expect(run).map((detail) => ({
          where: 'outcome',
          rule: 'expected flow',
          detail,
          severity: 'major' as const,
        })),
      )
      const verdict = await judge(
        RUBRIC,
        `${p.name}: ${p.goal}`,
        `Session: ${lesson.title}\nConcepts in order: ${items.map((i) => `[${i.id}] ${i.title}`).join(', ')}${p.focus ? `\nOpened from Focus Areas on: ${p.focus}` : ''}\n\n${record}`,
      )
      const s: Scenario = { name: `${p.lesson} · ${p.name}`, goal: p.goal, checks, verdict, record }
      results.push(s)
      expect(majors(s).map((i) => `${i.rule}: ${i.detail}`)).toEqual([])
    })
})
