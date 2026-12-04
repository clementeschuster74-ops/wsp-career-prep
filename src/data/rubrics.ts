import rubrics from 'virtual:wsp-data/rubrics'
import { QUESTION_INFO } from './questionIndex'
import type { Question, QuestionInfo } from './questionMeta'

// What the interviewer listens for in each bank question: its key points. They are two thirds of
// the question list's bytes and only matter where an answer is scored or shown, so they load apart
// from the list every page reads. Whatever scores an answer imports this file, so the points are
// there before it can run: a placement skip and offline scoring never wait for them.
export const RUBRICS = rubrics
const POINTS = new Map(
  Object.entries(QUESTION_INFO).flatMap(([section, questions]) =>
    questions.map((x, i) => [x.id, rubrics[section][i]] as const),
  ),
)

// The question with its key points. A student's own question, or a full one, already carries them.
export const withKeyPoints = <T extends QuestionInfo>(x: T): T & Pick<Question, 'keyPoints'> => ({
  keyPoints: POINTS.get(x.id) ?? undefined,
  ...x,
})
