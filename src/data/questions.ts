import answers from 'virtual:wsp-data/answers'
import { QUESTION_INFO } from './questionIndex'
import { questionCatalog } from './questionCatalog'
import { loadedQuestions, type Question } from './questionMeta'
import { ownQuestion } from './progress'
import { RUBRICS } from './rubrics'
import { normalize } from '@/lib/utils'

export { DIFFICULTIES, type Difficulty, type Question } from './questionMeta'
export { chapterOf, numberOf } from './questionCatalog'

// Full objects are only needed by the existing lazy bank, picker and interview routes.
export const QUESTIONS: Record<string, Question[]> = Object.fromEntries(
  Object.entries(QUESTION_INFO).map(([section, questions]) => [
    section,
    questions.map((x, i) => {
      const keyPoints = RUBRICS[section][i]
      return { ...x, ...(keyPoints && { keyPoints }), ...answers[section][i] }
    }),
  ]),
)
export const { questionsIn, TOPIC_QUESTIONS, questionById, questionByNumber } =
  questionCatalog(QUESTIONS)
loadedQuestions.byId = questionById
export const questionsByIds = (ids: string[]) =>
  ids.map((id) => questionById(id) ?? ownQuestion(id)).filter((x): x is Question => !!x)

// Every way this question is asked: the main wording first, then its variants.
export const wordingsOf = (x: Question) => [x.q, ...(x.variants ?? [])]

// The Question Bank's search: a question matches when its number, wordings or answer contain the
// query (already `normalize`d; empty matches everything).
const searchText = (x: Question) => normalize(`${x.number} ${wordingsOf(x).join(' ')} ${x.a}`)
const SEARCH = new WeakMap(
  Object.values(QUESTIONS)
    .flat()
    .map((x) => [x, searchText(x)]),
)
export const matchesSearch = (x: Question, q: string) =>
  !q || (SEARCH.get(x) ?? searchText(x)).includes(q)
