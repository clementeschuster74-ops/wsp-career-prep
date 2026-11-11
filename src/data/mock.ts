import { BEHAVIORAL_CHAPTER, CHAPTERS, type Chapter, type Role } from './curriculum'
import { conceptsOf, focusAreas } from './focus'
import { pickWording } from './drill'
import {
  lastScore,
  newConversation,
  type DrillRecord,
  type MockInterview,
  type MockList,
} from './progress'
import { bandOf } from './questionMeta'
import { questionByNumber, TOPIC_QUESTIONS, type QuestionInfo as Question } from './questionIndex'
import { askTierOf, inPrep, type AskTier } from './relevance'

// Mock interviews: what an interview is on, how hard and how long, and which questions it asks.
//
// A setup is four choices (role comes from the app's role setting): the mix (a full interview,
// technical only, or behavioral only, optionally narrowed to topics), a source (everything, or the
// student's own lists: what needs work, starred, not tried yet), difficulty, and length. Questions
// come from the role's list (see data/relevance), always-asked ones most often, so an interview tests
// what Questions and Home point to. A source or topic that runs short tops up with
// list questions first, then the rest of the bank.

export const BEHAVIORAL = BEHAVIORAL_CHAPTER

export type Mix = 'full' | 'technical' | 'behavioral'
export type Source = 'all' | 'needs-work' | 'starred' | 'not-tried'
export type Difficulty = 'standard' | 'advanced' | 'adaptive'
export type Length = 'quick' | 'interview' | 'superday'

export type MockSetup = {
  mix: Mix
  topics: Chapter[]
  source: Source
  difficulty: Difficulty
  length: Length
  // A set number of questions in one round, instead of the length's: a suggested interview's own
  // length, or all of a list (`whole`).
  count?: number
  whole?: boolean
  // A format that isn't a standard interview, with its own fixed questions (see FORMATS).
  format?: Format
  // The suggested interview it was started from, if any (for its card's last result).
  from?: string
  // A fixed list of questions (by number) to ask, and what to call it: the pool is exactly these.
  list?: MockList
}

// Formats beyond a standard interview. Each asks a fixed short script, in order. A Coffee chat is a
// casual networking call with a friendly analyst: your story, why the firm, something beyond the
// resume, then your questions for them. A Resume story is the resume walkthrough on its own, timed,
// always with a follow-up.
export type Format = 'coffee-chat' | 'resume-story'
export const FORMATS: Record<
  Format,
  { label: string; script: string[]; opening: string; seconds: number }
> = {
  'coffee-chat': {
    label: 'Coffee chat',
    script: ['BEH-2', 'BEH-11', 'BEH-95', 'BEH-10'],
    opening: 'Hey, thanks for making the time. I’m an analyst on the team, happy to chat.',
    seconds: 90,
  },
  'resume-story': {
    label: 'Resume story',
    script: ['BEH-1'],
    opening: 'Hi, thanks for coming in. Let’s start with the classic.',
    seconds: 120,
  },
}
// How long an answer should take, in seconds: the format's, or two minutes.
export const answerSeconds = (s: Pick<MockSetup, 'format'>) =>
  s.format ? FORMATS[s.format].seconds : 120

// How many rounds, and questions per round, an interview runs.
export const shapeOf = (s: Pick<MockSetup, 'length' | 'count'>) =>
  s.count ? { rounds: 1, perRound: s.count } : lengthOf(s.length)
// A list longer than this is capped (most important questions first).
export const MAX_COUNT = 40
// The length of an interview, in words: its usual length, or "All 23 questions".
export const lengthLabel = (s: MockSetup) =>
  s.count
    ? {
        label: s.whole ? `All ${s.count}` : `${s.count} questions`,
        detail: `${s.count} questions, ~${Math.round(s.count * 2.5)} min`,
      }
    : { label: lengthOf(s.length).label, detail: lengthOf(s.length).detail }

export const DEFAULT_SETUP: MockSetup = {
  mix: 'full',
  topics: [],
  source: 'all',
  difficulty: 'adaptive',
  length: 'interview',
}

// An interview of a fixed list: all of it, or the first MAX_COUNT picked by importance.
export const listSetup = (list: MockList): MockSetup => ({
  ...DEFAULT_SETUP,
  list,
  count: Math.min(list.numbers.length, MAX_COUNT),
  whole: list.numbers.length <= MAX_COUNT,
})

export const LENGTHS: Record<
  Length,
  { label: string; detail: string; rounds: number; perRound: number }
> = {
  quick: { label: 'Quick round', detail: 'About 8 questions, ~15 min', rounds: 1, perRound: 8 },
  interview: {
    label: 'Standard length',
    detail: 'About 15 questions, ~30–45 min',
    rounds: 1,
    perRound: 15,
  },
  superday: {
    label: 'Superday',
    detail: '4 rounds of 6, about an hour, a new interviewer each round',
    rounds: 4,
    perRound: 6,
  },
}
export const MIXES: Record<Mix, { label: string; detail: string }> = {
  full: { label: 'Full interview', detail: 'Behavioral and technical, like the real thing' },
  technical: { label: 'Technical', detail: 'Accounting, valuation, M&A, LBOs and more' },
  behavioral: { label: 'Behavioral & fit', detail: 'Your story, motivation and judgment' },
}
export const DIFFICULTIES: Record<Difficulty, { label: string; detail: string }> = {
  standard: { label: 'Standard', detail: 'A typical first round' },
  advanced: { label: 'Advanced', detail: 'Tougher questions, with follow-ups' },
  adaptive: { label: 'Adaptive', detail: 'Adjusts to how you’re doing' },
}
// Saved mocks keep legacy or unknown setup strings (difficulty 'mixed'); a table read with one
// falls back to the default instead of crashing the page that shows it.
const known = <K extends string>(
  table: Record<K, unknown>,
  key: string,
  fallback: NoInfer<K>,
): K => (Object.hasOwn(table, key) ? (key as K) : fallback)
export const difficultyOf = (d: string) => DIFFICULTIES[known(DIFFICULTIES, d, 'standard')]
const lengthOf = (l: string) => LENGTHS[known(LENGTHS, l, 'interview')]
export const SOURCES: Record<Source, { label: string; detail: string; empty: string }> = {
  all: {
    label: 'Your list',
    detail: 'The always- and often-asked questions for your role',
    empty: '',
  },
  'needs-work': {
    label: 'What needs work',
    detail: 'Questions you’re Shaky on, and your weak spots',
    empty: 'Drill some questions first. What comes out Shaky shows up here.',
  },
  starred: {
    label: 'Starred',
    detail: 'Questions you’ve starred',
    empty: 'Star questions in Questions to use them here.',
  },
  'not-tried': {
    label: 'Not tried yet',
    detail: 'Always-asked questions on your list you haven’t drilled',
    empty: 'You’ve tried every always-asked question on your list.',
  },
}

// How often each question is asked for the role decides how often it comes up: always-asked most,
// sometimes-asked only now and then, never-asked not at all while anything else is left. A source
// like Your list is the role's prep (always + usually asked).
const TIER_WEIGHT: Record<AskTier, number> = { always: 3, usually: 1.5, sometimes: 0.2, never: 0 }

// The topics an interview draws from.
function topicsFor(setup: MockSetup): readonly Chapter[] {
  if (setup.mix === 'behavioral') return [BEHAVIORAL]
  const topics = setup.topics.filter((c) => CHAPTERS.includes(c))
  const chosen = topics.length ? topics : CHAPTERS
  return setup.mix === 'technical' ? chosen.filter((c) => c !== BEHAVIORAL) : chosen
}

type Lists = { drills: Record<string, DrillRecord>; starred: Record<string, true> }

// The questions a source offers, before any top-up.
export function sourceQuestions(
  source: Source,
  role: Role,
  lists: Lists,
  topics?: readonly Chapter[],
) {
  const all = (topics ?? CHAPTERS).flatMap((c) => TOPIC_QUESTIONS[c])
  if (source === 'all') return all.filter((x) => inPrep(role, x))
  if (source === 'starred') return all.filter((x) => lists.starred[x.id])
  if (source === 'not-tried')
    return all.filter(
      (x) => askTierOf(role, x) === 'always' && lastScore(lists.drills[x.id]) === undefined,
    )
  const weak = new Set(focusAreas(lists.drills, {}).concepts.map((c) => c.concept.id))
  return all.filter((x) => {
    const score = lastScore(lists.drills[x.id])
    return bandOf(score) === 'shaky' || conceptsOf(x).some((c) => weak.has(c))
  })
}

const TOPIC_OF = new Map<string, Chapter>(
  CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c].map((x) => [x.id, c] as const)),
)
export const topicOf = (x: Question) => TOPIC_OF.get(x.id)!

// The pool an interview picks from: the source's questions in its topics. One that runs short is
// topped up from the role's list in those topics, then (say a topic with a short list for the role)
// the rest of the bank. Your own list's questions still come first (see `preferred`), and list
// questions outweigh the rest when picking. A fixed list is the pool as it is, never topped up.
export function interviewPool(setup: MockSetup, role: Role, lists: Lists) {
  if (setup.list) {
    const own = setup.list.numbers.flatMap((n) => questionByNumber(n) ?? [])
    return { pool: own, toppedUp: 0, own }
  }
  const topics = topicsFor(setup)
  const source = known(SOURCES, setup.source, 'all')
  const own = sourceQuestions(source, role, lists, topics)
  const { rounds: r, perRound: per } = shapeOf(setup)
  const needed = r * per
  if (own.length >= needed) return { pool: own, toppedUp: 0, own }
  const inOwn = new Set(own.map((x) => x.id))
  const rest = topics.flatMap((c) => TOPIC_QUESTIONS[c]).filter((x) => !inOwn.has(x.id))
  const onList = rest.filter((x) => inPrep(role, x))
  const extra = own.length + onList.length >= needed ? onList : rest
  // Picking from everything isn't a top-up of a list of your own.
  const toppedUp = source === 'all' ? 0 : Math.min(extra.length, needed - own.length)
  return { pool: [...own, ...extra], toppedUp, own }
}

export type Target = 'easy' | 'medium' | 'hard'
const DIFFICULTY_PREF: Record<Target, Record<Question['difficulty'], number>> = {
  easy: { easy: 3, medium: 1.5, hard: 0.3 },
  medium: { easy: 1, medium: 3, hard: 1 },
  hard: { easy: 0.3, medium: 1.5, hard: 3 },
}
export const startTarget = (d: Difficulty): Target =>
  d === 'standard' ? 'easy' : d === 'advanced' ? 'hard' : 'medium'
// Adaptive: a strong answer steps the next question up, a weak one steps it down.
export function nextTarget(d: Difficulty, current: Target, lastScoreOutOf10: number): Target {
  if (d !== 'adaptive') return current
  const order: Target[] = ['easy', 'medium', 'hard']
  const i = order.indexOf(current)
  return lastScoreOutOf10 >= 8
    ? order[Math.min(2, i + 1)]
    : lastScoreOutOf10 <= 4
      ? order[Math.max(0, i - 1)]
      : current
}

// The next question: weighted by its tier on the role's list and the difficulty wanted. In a full
// interview each round opens with a behavioral question and has one more later on.
export function pickNext(opts: {
  pool: Question[]
  used: Set<string>
  role: Role
  target: Target
  mix: Mix
  slot: number
  perRound: number
  // Questions from the student's own list come before top-ups.
  preferred?: Set<string>
  random?: () => number
}): Question | undefined {
  const { pool, used, role, target, mix, slot, perRound, preferred } = opts
  const random = opts.random ?? Math.random
  const behavioralSlot = mix === 'full' && (slot === 0 || slot === Math.floor(perRound * 0.6))
  let candidates = pool.filter((x) => !used.has(x.id))
  if (mix === 'full') {
    const wanted = candidates.filter((x) => (topicOf(x) === BEHAVIORAL) === behavioralSlot)
    if (wanted.length) candidates = wanted
  }
  if (preferred?.size) {
    const own = candidates.filter((x) => preferred.has(x.id))
    if (own.length) candidates = own
  }
  if (!candidates.length) return undefined
  const prefer = DIFFICULTY_PREF[known(DIFFICULTY_PREF, target, 'medium')]
  const weight = (x: Question) => TIER_WEIGHT[askTierOf(role, x)] * prefer[x.difficulty]
  const total = candidates.reduce((n, x) => n + weight(x), 0)
  let r = random() * total
  for (const x of candidates) {
    r -= weight(x)
    if (r <= 0) return x
  }
  return candidates.at(-1)
}

// A short line naming a setup, e.g. "Full interview · Adaptive · Interview length".
export function setupLine(s: MockSetup) {
  if (s.format) return FORMATS[s.format].label
  const mix = MIXES[known(MIXES, s.mix, 'full')].label
  const source = known(SOURCES, s.source, 'all')
  return [
    s.list ? s.list.name : s.topics.length ? `${mix}: ${s.topics.join(', ')}` : mix,
    source !== 'all' && SOURCES[source].label,
    difficultyOf(s.difficulty).label,
    lengthLabel(s).label,
  ]
    .filter(Boolean)
    .join(' · ')
}

// The whole setup in one sentence, for the coordinator to confirm: "a technical-heavy Investment
// Banking interview on LBO / Sponsors, about 15 questions from your starred questions, adaptive
// difficulty". A fixed list is named, with how much of it is asked: "“Valuation drills” for
// Investment Banking, all 6 questions, adaptive difficulty".
export function setupSentence(s: MockSetup, role: Role) {
  if (s.format) return `a ${FORMATS[s.format].label.toLowerCase()} for ${role}`
  if (s.list) {
    const n = s.list.numbers.length
    const size = s.whole
      ? `all ${n} ${n === 1 ? 'question' : 'questions'}`
      : `${s.count} of its ${n} questions`
    return `“${s.list.name}” for ${role}, ${size}, ${difficultyOf(s.difficulty).label.toLowerCase()} difficulty`
  }
  const mix = known(MIXES, s.mix, 'full')
  const kind = { full: 'full', technical: 'technical-heavy', behavioral: 'behavioral-heavy' }[mix]
  const what = s.length === 'superday' && !s.count ? 'Superday' : 'interview'
  const on = mix !== 'behavioral' && s.topics.length ? ` on ${s.topics.join(', ')}` : ''
  const { rounds, perRound } = lengthOf(s.length)
  const size = s.count
    ? `${s.whole ? 'all' : 'about'} ${s.count} ${s.count === 1 ? 'question' : 'questions'}`
    : rounds > 1
      ? `${rounds} rounds of ${perRound} questions`
      : `about ${perRound} questions`
  const from: Record<Source, string> = {
    all: '',
    'needs-work': ' on what needs work',
    starred: ' from your starred questions',
    'not-tried': ' you haven’t tried yet',
  }
  return `a ${kind} ${role} ${what}${on}, ${size}${from[known(SOURCES, s.source, 'all')]}, ${difficultyOf(s.difficulty).label.toLowerCase()} difficulty`
}

// Each round of a Superday is a different interviewer, more senior as the day goes on.
export const INTERVIEWERS = [
  'an Associate',
  'a Vice President',
  'a Director',
  'a Managing Director',
]

export function roundOpening(m: Pick<MockInterview, 'setup'>, round: number) {
  const format = (m.setup as MockSetup).format
  if (format) return FORMATS[format].opening
  const { rounds } = shapeOf(m.setup as MockSetup)
  return rounds > 1
    ? `Hi, thanks for coming in. I'm ${INTERVIEWERS[round]} on the team, and this is round ${round + 1} of ${rounds}. Let's get into it.`
    : `Hi, thanks for coming in. Let's get started.`
}

// The next question for an interview, or undefined when its round (or the pool) is used up.
export function nextQuestion(m: MockInterview, role: Role, lists: Lists) {
  const setup = m.setup as MockSetup
  const { perRound } = shapeOf(setup)
  const round = m.rounds.length - 1
  const slot = m.rounds[round]?.answers.length ?? 0
  if (slot >= perRound) return undefined
  // A format asks its script, in order
  if (setup.format) {
    const x = questionByNumber(FORMATS[setup.format].script[slot] ?? '')
    return x && { question: x, asked: x.q }
  }
  const { pool, own, toppedUp } = interviewPool(setup, role, lists)
  const used = new Set(
    m.rounds.flatMap((r) => r.answers.map((a) => questionByNumber(a.number)?.id ?? '')),
  )
  if (m.current) used.add(questionByNumber(m.current.number)?.id ?? '')
  const x = pickNext({
    pool,
    used,
    role,
    target: m.target as Target,
    mix: setup.mix,
    slot,
    perRound,
    preferred: toppedUp && own ? new Set(own.map((q) => q.id)) : undefined,
  })
  return x && { question: x, asked: pickWording(x, lists.drills[x.id]?.asked) }
}

// A new interview: its record, opening on the first question.
export function startMock(setup: MockSetup, role: Role, lists: Lists): MockInterview {
  const { id, startedAt } = newConversation()
  const m: MockInterview = {
    id,
    role,
    setup,
    startedAt,
    updatedAt: startedAt,
    done: false,
    target: startTarget(setup.difficulty),
    rounds: [{ turns: [], answers: [] }],
  }
  const first = nextQuestion(m, role, lists)
  const opening = roundOpening(m, 0)
  m.rounds[0].turns.push({ from: 'coach', text: first ? `${opening} ${first.asked}` : opening })
  if (first)
    m.current = {
      number: first.question.number,
      asked: first.asked,
      followUp: false,
      at: startedAt,
    }
  return m
}

// A mock's average score, and every score on its screens: one decimal, out of 10.
export const average = (scores: number[]) =>
  scores.length ? Math.round((scores.reduce((a, b) => a + b, 0) / scores.length) * 10) / 10 : null
export const outOf = (score: number | null) => (score === null ? '—' : `${score.toFixed(1)}/10`)
