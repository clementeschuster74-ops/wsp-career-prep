// Simple keyword matching between what a student types and the curriculum. Prototype stand-in
// for real semantic search: count the distinct meaningful words shared with a lesson's title
// (worth double) and intro.
import { CHAPTERS, CURRICULA, type Chapter, type Lesson, type Section } from './curriculum'

const STOPWORDS = new Set(
  (
    'a an and are as at be but by can do does for from how i if in into is it its me my of on or ' +
    'our so than that the their them then there these they this to up us was we what when where ' +
    'which who why will with would you your want wanted need learn know understand about explain ' +
    'tell help between vs versus get work works'
  ).split(' '),
)

// Lowercase words, minus stopwords, with plurals folded ("taxes" -> "tax", "multiples" -> "multiple").
export function keywords(text: string): string[] {
  const words = text.toLowerCase().match(/[a-z0-9&/]+/g) ?? []
  return [
    ...new Set(
      words
        .filter((w) => w.length > 1 && !STOPWORDS.has(w))
        .map((w) =>
          /(x|s|sh|ch)es$/.test(w)
            ? w.slice(0, -2)
            : w.length > 3 && w.endsWith('s')
              ? w.slice(0, -1)
              : w,
        ),
    ),
  ]
}

export type LessonMatch = {
  chapter: Chapter
  section: Section
  lesson: Lesson
  score: number
  // Most of what they typed is covered by this lesson (enough to ask before building a custom one).
  strong: boolean
}

export function matchLessons(query: string, limit = 3): LessonMatch[] {
  const q = keywords(query)
  if (q.length < 2) return []
  const matches: LessonMatch[] = []
  for (const chapter of CHAPTERS)
    for (const section of CURRICULA[chapter])
      for (const lesson of section.lessons) {
        const title = new Set(keywords(`${lesson.title} ${section.title}`))
        const intro = new Set(keywords(lesson.intro))
        let hits = 0
        let titleHits = 0
        let score = 0
        for (const w of q) {
          if (title.has(w)) {
            hits++
            titleHits++
            score += 2
          } else if (intro.has(w)) {
            hits++
            score += 1
          }
        }
        if (hits >= 2)
          matches.push({
            chapter,
            section,
            lesson,
            score,
            strong: hits / q.length >= 0.6 && (hits >= 3 || titleHits >= 2),
          })
      }
  return matches.sort((a, b) => b.score - a.score).slice(0, limit)
}
