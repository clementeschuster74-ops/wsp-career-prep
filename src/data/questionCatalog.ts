import { CHAPTERS, CURRICULA, type Chapter } from './curriculum'
import type { QuestionEntry } from './questionMeta'

const SECTION_CHAPTER: Record<string, Chapter> = Object.fromEntries(
  CHAPTERS.flatMap((c) => CURRICULA[c].map((s) => [s.id, c])),
)
export const chapterOf = (x: Pick<QuestionEntry, 'id'>) =>
  SECTION_CHAPTER[x.id.replace(/-\d+$/, '')]
export const numberOf = (x: Pick<QuestionEntry, 'number'>) => x.number

// Both projections keep one stable object per ID, including aliases and ordered lists.
export function questionCatalog<T extends QuestionEntry>(sections: Record<string, T[]>) {
  const questionsIn = (sectionId: string) => sections[sectionId] ?? []
  // Each number's digits are read once, not on every comparison of the sort.
  const order = new Map<T, number>()
  const digits = (x: T) => {
    let n = order.get(x)
    if (n === undefined) order.set(x, (n = Number(x.number.replace(/\D/g, ''))))
    return n
  }
  const TOPIC_QUESTIONS = Object.fromEntries(
    CHAPTERS.map((c) => [
      c,
      CURRICULA[c].flatMap((s) => questionsIn(s.id)).sort((x, y) => digits(x) - digits(y)),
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
    // Own keys only: a URL value like "constructor" must not find Object.prototype's. The type stays
    // T as before; callers already treat a miss as possible.
    questionByNumber: (n: string) =>
      (Object.hasOwn(byNumber, n.toLowerCase()) ? byNumber[n.toLowerCase()] : undefined) as T,
    questionById: (id: string) => (Object.hasOwn(byId, id) ? byId[id] : undefined) as T,
  }
}
