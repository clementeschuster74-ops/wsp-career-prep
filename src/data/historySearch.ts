import type { Chat } from './coachChats'
import { CHAPTERS, CURRICULA, type Chapter, type LessonStatus } from './curriculum'
import type { Lesson } from './lessons'
import {
  mocksByDate,
  mockTitle,
  type Conversation,
  type MockInterview,
  type Progress,
} from './progress'
import { sessionProgress, sessionStatus } from './sessionStatus'

// The student's history, for the sidebar and its search (⌘K): study sessions, mock interviews and
// Coach chats. The sidebar lists each newest first, by last activity. Search finds study sessions
// by title and their saved conversations by what was said (grouped by session, with a snippet
// around the first match), mock interviews by their transcripts, and chats by title. With no
// query, it lists recent ones to browse.

const LESSONS = CHAPTERS.flatMap((chapter) =>
  CURRICULA[chapter].flatMap((section) => section.lessons.map((lesson) => ({ lesson, chapter }))),
)

export type HistoryItem = { id: string; title: string; status: LessonStatus; at: number }
const newest = (a: { at: number }, b: { at: number }) => b.at - a.at

// Study sessions the student has started, by when they last studied them (a concept checked or a
// conversation continued).
export const studyHistory = (p: Progress): HistoryItem[] =>
  LESSONS.flatMap(({ lesson }) => {
    const status = sessionStatus(lesson, p)
    return status === 'not-started'
      ? []
      : [{ id: lesson.id, title: lesson.title, status, at: sessionProgress(lesson.id, p).last }]
  }).sort(newest)

// Mock interviews, by their last answer.
export const mockHistory = (p: Progress): HistoryItem[] =>
  mocksByDate(p).map((m) => ({
    id: m.id,
    title: mockTitle(m),
    status: m.done ? 'complete' : 'in-progress',
    at: m.updatedAt,
  }))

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

// Coach chats whose title matches (they're already newest first); a few recent ones with no query.
export function searchChats(rawQuery: string, chats: Chat[]): Chat[] {
  const query = rawQuery.trim().toLowerCase()
  if (!query) return chats.slice(0, 4)
  const terms = query.split(/\s+/).filter(Boolean)
  return chats.filter((c) => findMatch(c.title, query, terms))
}
