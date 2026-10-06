// Fake conversations for the prototype. No backend or AI: openers are canned and the coach
// "replies" from a short list.
import { CHAPTERS, CURRICULA, type Chapter, type Lesson, type Section } from './curriculum'
import { matchLessons } from './matching'

export type Message = { id: string; from: 'coach' | 'student'; text: string }

// The plan the coach "drafts" at the start of a custom session.
export type SessionPlan = {
  title: string
  steps: string[]
  related: { lessonId: string; title: string; section: string }[]
}

// A session the student built themselves. Lives in memory only (no backend).
export type CustomSession = { id: string; title: string; topic: string; chapter: Chapter }

// A session is either a curriculum lesson or a custom topic from "Build your own session".
// `fresh` means it was just built, so the chat plays the short "building" step first.
export type SessionRef =
  { kind: 'lesson'; lessonId: string } | { kind: 'custom'; session: CustomSession; fresh: boolean }

let nextId = 0
export const message = (from: Message['from'], text: string): Message => ({
  id: `m${++nextId}`,
  from,
  text,
})

// Seeded to match the design mock for this lesson; everything else gets a generic opener.
const SEEDED: Record<string, [Message['from'], string][]> = {
  // Margins, EBITDA & Non-Recurring Items
  'acc-fsa-1': [
    [
      'coach',
      "Hey there! Let's dive right in: When bankers and investors talk about EBITDA, why do you think they prefer it over net income as a profitability metric?",
    ],
    ['student', "it's a better proxy for cashflow"],
    [
      'coach',
      "Right, EBITDA is often seen as a proxy for cash flow because it excludes non-cash expenses like depreciation and amortization. But let's push on that a bit. Why do you think it's important to focus on cash flow in the first place? What does EBITDA help us understand about a business that net income might not?",
    ],
  ],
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

// A readable session title from whatever the student typed.
export function titleFromTopic(topic: string) {
  const t = topic.trim().replace(/[?.!]+$/, '')
  const title = t.charAt(0).toUpperCase() + t.slice(1)
  return title.length > 70 ? `${title.slice(0, 67).trimEnd()}…` : title
}

let customCount = 0
export const newCustomSession = (topic: string, chapter: Chapter): CustomSession => ({
  id: `custom-${++customCount}`,
  title: titleFromTopic(topic),
  topic: topic.trim(),
  chapter,
})

export function planFor(session: CustomSession): SessionPlan {
  return {
    title: session.title,
    steps: [
      'Pin down the core idea behind your question',
      'Work through a concrete example together',
      'Apply it to a real-world scenario and check your understanding',
    ],
    related: matchLessons(session.topic, 2).map((m) => ({
      lessonId: m.lesson.id,
      title: m.lesson.title,
      section: m.section.title,
    })),
  }
}

export function openSession(ref: SessionRef): {
  crumb: string
  title: string
  messages: Message[]
  plan?: SessionPlan
} {
  if (ref.kind === 'custom') {
    return {
      crumb: 'Custom session',
      title: ref.session.title,
      plan: planFor(ref.session),
      messages: [
        message(
          'coach',
          `Let's get into it. To start, tell me what you already know about this and where it stops making sense for you.`,
        ),
      ],
    }
  }
  const found = findLesson(ref.lessonId)
  if (!found) return { crumb: '', title: '', messages: [] }
  const seeded = SEEDED[ref.lessonId]
  return {
    crumb: found.section.title,
    title: found.lesson.title,
    messages: seeded
      ? seeded.map(([from, text]) => message(from, text))
      : [
          message(
            'coach',
            `Hey there! Let's dive into ${found.lesson.title}. Before we get into it, what do you already know about this topic, and which part feels least clear?`,
          ),
        ],
  }
}

const REPLIES = [
  'Good start. Can you walk me through a quick example to show how that works in practice?',
  "That's part of it. What would change if the company had a lot more debt?",
  'Nice. Now flip it around: when would that reasoning break down?',
  'Exactly. How would you explain that to a colleague in two sentences?',
]
export const coachReply = (turn: number) => REPLIES[turn % REPLIES.length]
