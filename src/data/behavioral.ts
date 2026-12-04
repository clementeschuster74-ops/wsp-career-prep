import { mockFinished } from './activity'
import { BEHAVIORAL_CHAPTER, type Role } from './curriculum'
import { lastScore, type MockInterview, type Progress } from './progress'
import { questionByNumber, TOPIC_QUESTIONS, wordingOf } from './questionIndex'
import { bandOf } from './questionMeta'
import { askTierOf } from './relevance'

// Behavioral readiness: a short set of milestones per role, each checked off from what the app
// already saves. Most are a question nailed on its latest try (in a drill or a mock interview, whose
// answers are saved as drills); three are mock interviews passed. A role is ready when Technical
// reaches Managing Director (data/readiness) and every milestone here is done.
// In order, by group:
//   story    your story: every always-asked behavioral question for the role, and "Why [role]?"
//   stories  the four stories: leadership, teamwork, a failure, a conflict (all four)
//   piece    the role's signature piece
//   mock     three mock interviews passed: behavioral & fit, technical, and a final round

// Each role's "Why [role]?" and its signature piece: the one thing the student brings prepared.
const FOR_ROLE: Record<Role, { why: string; piece: { name: string; number: string } }> = {
  'Investment Banking': {
    why: 'BEH-3',
    piece: { name: 'A deal you’ve followed', number: 'IND-21' },
  },
  'Private Equity': {
    why: 'BEH-4',
    piece: { name: 'An investment you’d make', number: 'LBO-53' },
  },
  // No question about a distressed situation yet, so the deal you've followed stands in
  Restructuring: {
    why: 'BEH-157',
    piece: { name: 'A situation you’ve followed', number: 'IND-21' },
  },
  'Hedge Fund / Equity Research': {
    why: 'BEH-155',
    piece: { name: 'A stock pitch', number: 'MKT-51' },
  },
  'Corporate FP&A': {
    why: 'BEH-156',
    piece: { name: 'Why this company', number: 'BEH-11' },
  },
  'Sales & Trading': {
    why: 'BEH-77',
    piece: { name: 'A trade idea', number: 'MKT-54' },
  },
}
// The stories every interview draws on; all four nailed.
export const STORY_QUESTIONS = [
  { name: 'A leadership story', number: 'BEH-56' },
  { name: 'A teamwork story', number: 'BEH-8' },
  { name: 'A failure story', number: 'BEH-70' },
  { name: 'A conflict story', number: 'BEH-18' },
]
const STORIES = STORY_QUESTIONS.map((x) => x.number)
// "Tell me about yourself"
const ABOUT_YOU = 'BEH-2'

export type MilestoneGroup = 'story' | 'stories' | 'piece' | 'mock'
export type Milestone = {
  id: string
  group: MilestoneGroup
  name: string
  // How it's done, in a line.
  detail: string
  done: boolean
  // The question to drill for it (none for a mock).
  number?: string
  // A mock's kind, for opening the right interview.
  mock?: MockKind
}

const nailed = (progress: Progress, number: string) => {
  const x = questionByNumber(number)
  return !!x && bandOf(lastScore(progress.drills[x.id])) === 'nailed'
}

// Your story's questions for a role: its always-asked behavioral questions, by number, plus its
// "Why [role]?" if that isn't one; never a story or the signature piece, which have their own.
export function storyQuestions(role: Role): string[] {
  const { why, piece } = FOR_ROLE[role]
  const always = TOPIC_QUESTIONS[BEHAVIORAL_CHAPTER].filter(
    (x) => askTierOf(role, x) === 'always',
  ).map((x) => x.number)
  return (
    [...new Set([...always, why])]
      .filter((n) => n !== piece.number && !STORIES.includes(n))
      // "Tell me about yourself" first, as interviews open; the rest by number
      .sort(
        (a, b) =>
          Number(b === ABOUT_YOU) - Number(a === ABOUT_YOU) ||
          a.localeCompare(b, undefined, { numeric: true }),
      )
  )
}

// The question sets a Home stage drills, one after another: your story's questions, and the four
// stories with the signature piece. Each item of the stage opens its set at that question.
export const QUESTION_SETS = { story: 'Your Story', stories: 'Behavioral Stories' } as const
export type QuestionSet = keyof typeof QUESTION_SETS
export const setQuestions = (role: Role, set: QuestionSet): string[] =>
  set === 'story' ? storyQuestions(role) : [...STORIES, FOR_ROLE[role].piece.number]

// A question's name as a milestone: the question, without a closing period.
const nameOf = (number: string) =>
  (wordingOf(questionByNumber(number)) ?? number).replace(/\.$/, '')

export function milestones(role: Role, progress: Progress): Milestone[] {
  const { piece } = FOR_ROLE[role]
  const question = (group: MilestoneGroup, number: string, name = nameOf(number)) => ({
    id: number,
    group,
    name,
    // The signature piece is a technical question: named until the wordings load (lib/wording).
    detail: `Nail “${wordingOf(questionByNumber(number)) ?? name}”`,
    done: nailed(progress, number),
    number,
  })
  return [
    ...storyQuestions(role).map((n) => question('story', n)),
    ...STORY_QUESTIONS.map((x) => question('stories', x.number, x.name)),
    question('piece', piece.number, piece.name),
    ...MOCKS.map((k) => mockMilestone(role, progress, k)),
  ]
}

// Every question a milestone names, for checking they all exist.
export const MILESTONE_QUESTIONS = [
  ABOUT_YOU,
  ...STORIES,
  ...Object.values(FOR_ROLE).flatMap((r) => [r.why, r.piece.number]),
]

// ---- Mock interviews: the exam, three of them, each passed
//   behavioral   behavioral and fit questions (not a coffee chat or resume story)
//   technical    technical questions across categories (not a single category's mock)
//   final        a full, advanced interview: the Superday for IB, the Advanced Interview elsewhere
// Passed: finished, at least 4 answers, at least 75% of them Almost There or better, and none of
// the role's always-asked questions Shaky.
export const MOCKS = ['behavioral', 'technical', 'final'] as const
export type MockKind = (typeof MOCKS)[number]
export const MOCK_NAME: Record<MockKind, string> = {
  behavioral: 'A behavioral & fit mock',
  technical: 'A technical mock',
  final: 'A final-round mock',
}
export const PASS = { share: 0.75, min: 4 }

export const mockKindOf = (m: MockInterview) => mockKindOfSetup(m.setup)
// A setup's kind, saved or suggested. A fixed list of questions is none of them: the role's mocks
// are the kinds of interview, not a few chosen questions.
export function mockKindOfSetup(s: {
  mix: string
  topics: readonly string[]
  difficulty: string
  length?: string
  format?: string
  list?: unknown
}): MockKind | null {
  if (s.list) return null
  if (s.mix === 'behavioral' && !s.format) return 'behavioral'
  if (s.mix === 'technical' && s.topics.length !== 1) return 'technical'
  if (s.mix === 'full' && (s.difficulty === 'advanced' || s.length === 'superday')) return 'final'
  return null
}

// How a finished mock went: its answers at Almost There or better, and whether that passes.
export function mockResult(role: Role, m: MockInterview) {
  const answers = m.rounds.flatMap((r) => r.answers)
  const good = answers.filter((a) => ['almost', 'nailed'].includes(bandOf(a.score))).length
  // How many always-asked questions came back Shaky (any one fails the mock)
  const shakyAlways = answers.filter((a) => {
    const x = questionByNumber(a.number)
    return !!x && askTierOf(role, x) === 'always' && bandOf(a.score) === 'shaky'
  }).length
  const passed =
    m.done && answers.length >= PASS.min && good / answers.length >= PASS.share && !shakyAlways
  return { answers: answers.length, good, shakyAlways, passed }
}

// One kind of mock so far: whether it's passed, and the best finished try (by share of good answers).
export function mockProgress(role: Role, progress: Progress, kind: MockKind) {
  const tries = Object.values(progress.mocks)
    .filter((m) => mockFinished(m) && mockKindOf(m) === kind)
    .map((m) => mockResult(role, m))
  const passed = tries.some((t) => t.passed)
  const best = [...tries].sort((a, b) => b.good / (b.answers || 1) - a.good / (a.answers || 1))[0]
  return {
    kind,
    passed,
    best,
    // Short, for the checklist's right side: passed, not tried, or how the best try went
    detail: passed
      ? 'Passed'
      : !best
        ? 'Not yet'
        : best.answers < PASS.min
          ? `Too short (${best.answers})`
          : `Best ${best.good} of ${best.answers}${best.shakyAlways ? ` · ${best.shakyAlways} shaky` : ''}`,
  }
}
export type MockProgress = ReturnType<typeof mockProgress>

function mockMilestone(role: Role, progress: Progress, kind: MockKind): Milestone {
  const { passed, detail } = mockProgress(role, progress, kind)
  return {
    id: `mock-${kind}`,
    group: 'mock',
    mock: kind,
    name: MOCK_NAME[kind],
    detail,
    done: passed,
  }
}
