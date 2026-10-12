import { CHAPTERS, CURRICULA, type Chapter } from './curriculum'
import type { QuestionInfo } from './questionMeta'

const SECTION_CHAPTER: Record<string, Chapter> = Object.fromEntries(
  CHAPTERS.flatMap((c) => CURRICULA[c].map((s) => [s.id, c])),
)
export const chapterOf = (x: Pick<QuestionInfo, 'id'>) => SECTION_CHAPTER[x.id.replace(/-\d+$/, '')]
export const numberOf = (x: Pick<QuestionInfo, 'number'>) => x.number

// Both projections keep one stable object per ID, including aliases and ordered lists.
export function questionCatalog<T extends QuestionInfo>(sections: Record<string, T[]>) {
  const questionsIn = (sectionId: string) => sections[sectionId] ?? []
  const TOPIC_QUESTIONS = Object.fromEntries(
    CHAPTERS.map((c) => [
      c,
      CURRICULA[c]
        .flatMap((s) => questionsIn(s.id))
        .sort((x, y) => Number(x.number.replace(/\D/g, '')) - Number(y.number.replace(/\D/g, ''))),
    ]),
  ) as Record<Chapter, T[]>
  const all = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
  const byNumber: Record<string, T> = Object.fromEntries(
    all.flatMap((x) => [x.number, ...(x.aliases ?? [])].map((n) => [n.toLowerCase(), x])),
  )
  const byId: Record<string, T> = Object.fromEntries(all.map((x) => [x.id, x]))
  return {
    questionsIn,
    TOPIC_QUESTIONS,
    questionByNumber: (n: string) => byNumber[n.toLowerCase()],
    questionById: (id: string) => byId[id],
  }
}
