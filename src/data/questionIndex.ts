import sections from 'virtual:wsp-data/questions'
import { questionCatalog } from './questionCatalog'
import { ownQuestion } from './progress'
import type { QuestionEntry, QuestionInfo } from './questionMeta'

// Every question without its wording (data/questionText, which the pages that show or ask
// questions import), its key points (data/rubrics) or its ideal answer (data/questions): what Home
// counts and orders by, a tenth of the bytes.
export const QUESTION_INFO: Record<string, QuestionEntry[]> = sections
export const { questionsIn, TOPIC_QUESTIONS, questionById, questionByNumber } =
  questionCatalog(QUESTION_INFO)
export { chapterOf, numberOf } from './questionCatalog'
export type { QuestionEntry, QuestionInfo } from './questionMeta'
export const questionsByIds = (ids: string[]) =>
  ids.map((id) => questionById(id) ?? ownQuestion(id)).filter((x): x is QuestionEntry => !!x)

// A question's wording where a page names one without waiting for them all (Home): the behavioral
// questions carry theirs from the start; any other is undefined until data/questionText has
// loaded, which `useWording` (lib/wording) asks for and draws again on.
export const wordingOf = (x: QuestionEntry | undefined) =>
  (x as Partial<QuestionInfo> | undefined)?.q
