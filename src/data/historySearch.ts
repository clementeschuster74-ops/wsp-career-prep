import { CHAPTERS, CURRICULA, type Chapter } from './curriculum'
import type { Lesson } from './lessons'
import type { Conversation, MockInterview } from './progress'

// Search over the student's study history: study sessions by title, and the text of their saved
// conversations. Results are grouped by session (the parent), each with its matching
// conversations (the children) and a snippet around the first match. With no query, it lists
// recent conversations to browse. Mock interviews will join the same search.

const LESSONS = CHAPTERS.flatMap((chapter) =>
  CURRICULA[chapter].flatMap((section) => section.lessons.map((lesson) => ({ lesson, chapter }))),
)

export type ConversationHit = {
  conversation: Conversation
  // The message the match is in, and the text around it, split so the match can be highlighted.
  at: number
  snippet: [before: string, match: string, after: string]
}
export type SessionHit = {
  lesson: Lesson
  chapter: Chapter
  titleMatch: boolean
  conversations: ConversationHit[]
}

const SNIPPET = 48

// The first place `terms` match in `text`: the whole query if it appears as typed, otherwise
// every word somewhere in the text (matched at the first word found).
function findMatch(text: string, query: string, terms: string[]) {
  const lower = text.toLowerCase()
  const whole = lower.indexOf(query)
  if (whole >= 0) return { start: whole, length: query.length }
  if (terms.length < 2 || !terms.every((t) => lower.includes(t))) return null
  const start = lower.indexOf(terms[0])
  return { start, length: terms[0].length }
}

function snippetOf(text: string, start: number, length: number): ConversationHit['snippet'] {
  const from = Math.max(0, start - SNIPPET)
  const to = Math.min(text.length, start + length + SNIPPET)
  return [
    `${from > 0 ? '…' : ''}${text.slice(from, start)}`,
    text.slice(start, start + length),
    `${text.slice(start + length, to)}${to < text.length ? '…' : ''}`,
  ]
}

export function searchHistory(
  rawQuery: string,
  conversations: Record<string, Conversation>,
): SessionHit[] {
  const all = Object.values(conversations).sort((a, b) => b.updatedAt - a.updatedAt)
  const query = rawQuery.trim().toLowerCase()
  const byLesson = (id: string) => LESSONS.find((l) => l.lesson.id === id)

  // Nothing typed: recent conversations, grouped by session, most recent first.
  if (!query) {
    const groups: SessionHit[] = []
    for (const c of all.slice(0, 12)) {
      const found = byLesson(c.lessonId)
      if (!found) continue
      let group = groups.find((g) => g.lesson.id === c.lessonId)
      if (!group) groups.push((group = { ...found, titleMatch: false, conversations: [] }))
      const last = c.messages.length - 1
      group.conversations.push({
        conversation: c,
        at: Math.max(0, last),
        snippet: ['', '', (c.messages[last]?.text ?? '').slice(0, SNIPPET * 2)],
      })
    }
    return groups
  }

  const terms = query.split(/\s+/).filter(Boolean)
  const hits: SessionHit[] = []
  for (const { lesson, chapter } of LESSONS) {
    const titleMatch = !!findMatch(lesson.title, query, terms)
    const matches: ConversationHit[] = []
    for (const c of all.filter((c) => c.lessonId === lesson.id)) {
      for (const [i, m] of c.messages.entries()) {
        const match = findMatch(m.text, query, terms)
        if (match) {
          matches.push({
            conversation: c,
            at: i,
            snippet: snippetOf(m.text, match.start, match.length),
          })
          break
        }
      }
    }
    if (titleMatch || matches.length)
      hits.push({ lesson, chapter, titleMatch, conversations: matches })
  }
  // Sessions with matching conversations first (most recent), then title-only matches.
  const latest = (h: SessionHit) => h.conversations[0]?.conversation.updatedAt ?? 0
  return hits.sort((a, b) => latest(b) - latest(a))
}

// Mock interviews whose transcripts match, most recent first, each with a snippet.
export type MockHit = {
  mock: MockInterview
  round: number
  at: number
  snippet: ConversationHit['snippet']
}
export function searchMocks(rawQuery: string, mocks: Record<string, MockInterview>): MockHit[] {
  const all = Object.values(mocks).sort((a, b) => b.updatedAt - a.updatedAt)
  const query = rawQuery.trim().toLowerCase()
  if (!query)
    return all.slice(0, 4).map((m) => ({
      mock: m,
      round: 0,
      at: 0,
      snippet: ['', '', m.rounds[0]?.turns.at(-1)?.text.slice(0, SNIPPET * 2) ?? ''],
    }))
  const terms = query.split(/\s+/).filter(Boolean)
  const hits: MockHit[] = []
  for (const m of all) {
    found: for (const [r, round] of m.rounds.entries())
      for (const [i, t] of round.turns.entries()) {
        const match = findMatch(t.text, query, terms)
        if (match) {
          hits.push({
            mock: m,
            round: r,
            at: i,
            snippet: snippetOf(t.text, match.start, match.length),
          })
          break found
        }
      }
  }
  return hits
}
