import sections from 'virtual:wsp-data/questions'
import { questionCatalog } from './questionCatalog'
import { ownQuestion } from './progress'
import type { QuestionInfo } from './questionMeta'

// The questions without their key points (data/rubrics, which whatever scores an answer imports,
// so placement skips and offline scoring never wait for them) or their ideal answers (data/questions).
export const QUESTION_INFO: Record<string, QuestionInfo[]> = sections
export const { questionsIn, TOPIC_QUESTIONS, questionById, questionByNumber } =
  questionCatalog(QUESTION_INFO)
export { chapterOf, numberOf } from './questionCatalog'
export type { QuestionInfo } from './questionMeta'
export const questionsByIds = (ids: string[]) =>
  ids.map((id) => questionById(id) ?? ownQuestion(id)).filter((x): x is QuestionInfo => !!x)
