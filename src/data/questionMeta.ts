// Question Bank types and labels, apart from the questions themselves so screens and URLs can use
// them without loading ~2,000 questions.
export type Difficulty = 'easy' | 'medium' | 'hard'

export type Question = {
  id: string
  // Permanent reference like "ACC-12", stored in the data so links and mentions never shift.
  number: string
  // The study session that covers this question; `lessons` lists more when several do (the first
  // is the main one, used for the drill's hand-off).
  lesson: string
  lessons?: string[]
  q: string
  a: string
  // What the interviewer listens for: 3–4 short must-say points, the last optionally a
  // "Watch out: " trap. Shown under the ideal answer on the question page.
  keyPoints?: string[]
  // How to structure a strong answer, step by step (most questions).
  framework?: string[]
  // One coaching tip on delivering this answer.
  coachTip?: string
  difficulty: Difficulty
  // Other ways interviewers really ask this same question (same answer). The drill picks among
  // the main wording and these. Empty or absent when it's only asked one way.
  variants?: string[]
  // Numbers of duplicate questions merged into this one, so old links still find it.
  aliases?: string[]
}

// A question as the pages that show or ask it read it. The key points load with whatever scores
// an answer (data/rubrics), and the answer side (answer, framework, coach tip) with the full
// questions.
export type QuestionInfo = Omit<Question, 'a' | 'framework' | 'coachTip' | 'keyPoints'>
// What every page reads, Home first: a question without its wording (data/questionText).
export type QuestionEntry = Omit<QuestionInfo, 'q' | 'variants'>

// Set when the full questions' chunk runs (a page or the idle prefetch loaded it), so code holding
// metadata can use the full question at once instead of waiting a frame for import().
export const loadedQuestions: { byId?: (id: string) => Question | undefined } = {}

// How often a question comes up in interviews for the role, as screens show it (see
// data/relevance): always and often asked (stored as `usually`) make up the role's list; rarely
// asked (`sometimes`) is extra practice. `word` is the label inside a sentence ("63 always-asked
// questions").
export type ListTier = 'always' | 'usually' | 'sometimes'
export const LIST_TIERS: { id: ListTier; label: string; word: string }[] = [
  { id: 'always', label: 'Always asked', word: 'always-asked' },
  { id: 'usually', label: 'Often asked', word: 'often-asked' },
  { id: 'sometimes', label: 'Rarely asked', word: 'rarely-asked' },
]
export const TIER_LABEL = Object.fromEntries(LIST_TIERS.map((t) => [t.id, t])) as Record<
  ListTier,
  (typeof LIST_TIERS)[number]
>

// The Question Bank's sort orders; by number, low to high, is the default. Frequency is how often it
// comes up for the role (always, then usually, then the rest). Ties go by number. Questions
// without a score go last in either score order.
export const SORTS = [
  { id: 'number', label: '#: low to high' },
  { id: 'number-desc', label: '#: high to low' },
  { id: 'asked', label: 'Frequency: most asked first' },
  { id: 'asked-asc', label: 'Frequency: least asked first' },
  { id: 'difficulty-desc', label: 'Difficulty: hardest first' },
  { id: 'difficulty-asc', label: 'Difficulty: easiest first' },
  { id: 'score-desc', label: 'Score: high to low' },
  { id: 'score-asc', label: 'Score: low to high' },
] as const
export type SortId = (typeof SORTS)[number]['id']

export const DIFFICULTIES: { id: Difficulty; label: string }[] = [
  { id: 'easy', label: 'Easy' },
  { id: 'medium', label: 'Medium' },
  { id: 'hard', label: 'Hard' },
]

// How a question's latest drill went, as students see it: a band, never a number (the 0–10 score
// stays internal). "Not Drilled" is any question without a score yet: never drilled, or drilled
// before scores were kept.
export const SCORE_BANDS = [
  { id: 'none', label: 'Not Drilled', min: -1, max: -1 },
  { id: 'shaky', label: 'Shaky', min: 0, max: 6 },
  { id: 'almost', label: 'Almost There', min: 7, max: 9 },
  { id: 'nailed', label: 'Nailed It', min: 10, max: 10 },
] as const
export type ScoreBand = (typeof SCORE_BANDS)[number]['id']

// The band a 0–10 score falls in, or 'none' without one. Goes by each band's lower bound, so an
// average between whole numbers (6.5) lands in the band below the next one (Shaky).
export const bandOf = (score?: number | null): ScoreBand =>
  score === undefined || score === null
    ? 'none'
    : ([...SCORE_BANDS].reverse().find((b) => b.id !== 'none' && score >= b.min)?.id ?? 'shaky')
export const bandLabel = (score?: number | null) =>
  SCORE_BANDS.find((b) => b.id === bandOf(score))!.label

// The student's own tags for a question, set by hand, one at a time (Mastered or Weak; Starred is
// its own bookmark). They never change its score, which only drills set and Progress reports.
export const TAGS = [
  { id: 'mastered', label: 'Mastered' },
  { id: 'weak', label: 'Weak' },
] as const
export type Tag = (typeof TAGS)[number]['id']
