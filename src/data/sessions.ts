// Study sessions' conversations: how each opens, and finding sessions. The tutor's replies come
// from the AI (server/session.ts).
import { CHAPTERS, CURRICULA, type Chapter, type Lesson, type Section } from './curriculum'
import { normalize } from '@/lib/utils'

export type Message = { id: string; from: 'coach' | 'student'; text: string }

// A session is a curriculum lesson.
export type SessionRef = { kind: 'lesson'; lessonId: string }

let nextId = 0
export const message = (from: Message['from'], text: string): Message => ({
  id: `m${++nextId}`,
  from,
  text,
})

// Study sessions matching a search, as the library's search matches: title matches first, then the
// intro or section name.
export function matchingLessons(query: string): Lesson[] {
  const q = normalize(query.trim())
  if (!q) return []
  const all = CHAPTERS.flatMap((c) =>
    CURRICULA[c].flatMap((section) => section.lessons.map((lesson) => ({ lesson, section }))),
  )
  const hit = (text: string) => normalize(text).includes(q)
  return [
    ...all.filter(({ lesson }) => hit(lesson.title)),
    ...all.filter(
      ({ lesson, section }) => !hit(lesson.title) && hit(`${lesson.intro} ${section.title}`),
    ),
  ].map(({ lesson }) => lesson)
}

export function findLesson(
  lessonId: string,
): { chapter: Chapter; section: Section; lesson: Lesson } | null {
  for (const chapter of CHAPTERS)
    for (const section of CURRICULA[chapter]) {
      const lesson = section.lessons.find((l) => l.id === lessonId)
      if (lesson) return { chapter, section, lesson }
    }
  return null
}

// `title` is given for a session the student built, which the curriculum doesn't hold (data/built).
export function openSession(
  ref: SessionRef,
  title = findLesson(ref.lessonId)?.lesson.title ?? '',
): { title: string; messages: Message[] } {
  if (!title) return { title: '', messages: [] }
  return {
    title,
    messages: [
      message(
        'coach',
        `Hey there! Let's dive into ${title}. Before we get into it, what do you already know about this topic, and which part feels least clear?`,
      ),
    ],
  }
}

// The tutor's reply when the AI can't be reached: said plainly, never a stock reply that ignores
// what the student wrote.
export const TUTOR_OFFLINE =
  "I can't reach the AI tutor right now, so I can't respond to that yet. Send it again in a moment."
