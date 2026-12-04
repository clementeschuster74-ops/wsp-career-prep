import wording from 'virtual:wsp-data/wording'
import type { Chapter } from './curriculum'
import * as index from './questionIndex'
import type { QuestionEntry, QuestionInfo } from './questionMeta'
import { wordingLoaded } from '@/lib/wording'

// The questions with their wording: how each is asked, and the other ways interviewers ask it.
// It is most of the question list's bytes, and Home counts and orders questions without it, so it
// loads apart, with the pages that show or ask questions. Importing this file puts each wording on
// its question (the same objects data/questionIndex hands out), so whatever imports it can read
// `q` on any of them.
for (const [section, questions] of Object.entries(index.QUESTION_INFO))
  questions.forEach((x, i) => Object.assign(x, wording[section][i]))
wordingLoaded()

export const withText = <T extends QuestionEntry>(x: T) =>
  x as T & Pick<QuestionInfo, 'q' | 'variants'>
export const QUESTION_INFO = index.QUESTION_INFO as Record<string, QuestionInfo[]>
export const TOPIC_QUESTIONS = index.TOPIC_QUESTIONS as Record<Chapter, QuestionInfo[]>
export const questionsIn = index.questionsIn as (sectionId: string) => QuestionInfo[]
export const questionById = index.questionById as (id: string) => QuestionInfo
export const questionByNumber = index.questionByNumber as (n: string) => QuestionInfo
export const questionsByIds = index.questionsByIds as (ids: string[]) => QuestionInfo[]
export { chapterOf, numberOf } from './questionCatalog'
export type { QuestionEntry, QuestionInfo } from './questionMeta'
