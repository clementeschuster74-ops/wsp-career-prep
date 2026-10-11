import { CHAPTERS, CURRICULA, type Chapter } from './curriculum'
import type { Question } from './questionMeta'
import { ownQuestion } from './progress'
import { normalize } from '@/lib/utils'

// The Question Bank: our own interview questions with ideal answers. One JSON file per curriculum
// section in ./questions (named by section id), so questions share the Study Sessions sections
// and each one links to the study session that covers it (`lesson`).
export { DIFFICULTIES, type Difficulty, type Question } from './questionMeta'

const files = import.meta.glob<Question[]>('./questions/*.json', { eager: true, import: 'default' })
// Sections that have been reviewed for duplicates and variants live in ./variants, one file per
// section, and replace that section's ./questions file. Each item is a kept question (with its
// permanent number), any duplicates merged into it (`aliases`), and its variants.
type ConceptFile = (Omit<Question, 'id'> & { id: string; title?: string })[]
const concepts = import.meta.glob<ConceptFile>('./variants/*.json', {
  eager: true,
  import: 'default',
})
const sectionOf = (path: string) => path.replace(/^.*\/|\.json$/g, '')

// By permanent number (ACC-1, ACC-2…), which follows the order the bank was written in. How much a
// question matters depends on the role (see data/relevance), so screens sort by that themselves.
const byNumber = (x: Question, y: Question) =>
  Number(x.number.replace(/\D/g, '')) - Number(y.number.replace(/\D/g, ''))

// Keyed by section id. A reviewed section keeps each kept question's original id, so stars and
// drill history carry over.
export const QUESTIONS: Record<string, Question[]> = Object.fromEntries(
  Object.entries(files).map(([path, questions]) => {
    const section = sectionOf(path)
    const reviewed = Object.entries(concepts).find(([p]) => sectionOf(p) === section)?.[1]
    if (!reviewed) return [section, questions]
    const idOf = Object.fromEntries(questions.map((x) => [x.number, x.id]))
    return [
      section,
      reviewed.map(({ title: _title, ...c }) => ({ ...c, id: idOf[c.number] ?? c.id })),
    ]
  }),
)

export const questionsIn = (sectionId: string) => QUESTIONS[sectionId] ?? []

// Question ids are `${sectionId}-NNN`, and each section belongs to one topic.
const SECTION_CHAPTER: Record<string, Chapter> = Object.fromEntries(
  CHAPTERS.flatMap((c) => CURRICULA[c].map((s) => [s.id, c])),
)
export const chapterOf = (x: Pick<Question, 'id'>) => SECTION_CHAPTER[x.id.replace(/-\d+$/, '')]

// Each topic's questions, by number.
export const TOPIC_QUESTIONS: Record<Chapter, Question[]> = Object.fromEntries(
  CHAPTERS.map((c) => [c, CURRICULA[c].flatMap((s) => questionsIn(s.id)).sort(byNumber)]),
) as Record<Chapter, Question[]>

// Numbers are topic code plus a count within the topic (ACC, EV, VAL, MA, LBO, FM, MKT, BT, IND,
// BEH). They were first assigned in default order; a new question takes the next unused number.
export const numberOf = (x: Question) => x.number

// Merged duplicates' numbers (aliases) find the question they were merged into.
const BY_NUMBER: Record<string, Question> = Object.fromEntries(
  CHAPTERS.flatMap((c) =>
    TOPIC_QUESTIONS[c].flatMap((x) =>
      [x.number, ...(x.aliases ?? [])].map((n) => [n.toLowerCase(), x]),
    ),
  ),
)
export const questionByNumber = (n: string) => BY_NUMBER[n.toLowerCase()]

const BY_ID: Record<string, Question> = Object.fromEntries(
  CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c].map((x) => [x.id, x])),
)
export const questionById = (id: string) => BY_ID[id]
// Questions by id, in that order (a study set's, which can hold the student's own), skipping any
// no longer found.
export const questionsByIds = (ids: string[]) =>
  ids.map((id) => questionById(id) ?? ownQuestion(id)).filter((x): x is Question => !!x)

// Every way this question is asked: the main wording first, then its variants.
export const wordingsOf = (x: Question) => [x.q, ...(x.variants ?? [])]

// The Question Bank's search: a question matches when its number, wordings or answer contain the
// query (already `normalize`d; empty matches everything).
export const matchesSearch = (x: Question, q: string) =>
  !q || normalize(`${x.number} ${wordingsOf(x).join(' ')} ${x.a}`).includes(q)
