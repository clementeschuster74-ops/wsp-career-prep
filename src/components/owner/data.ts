import { useEffect, useState } from 'react'
import { REASONS } from '@/components/questions/reportReasons'
import { CHAPTER_SHORT, type Chapter } from '@/data/curriculum'
import type { QuestionInfo } from '@/data/questionMeta'

// What the command center reads (resume-builder/store.py summary() and visitor()) and the labels it
// shows. Each student is a random browser ID, with the name they gave on the welcome screen if any.

export type Band = 'Shaky' | 'Almost There' | 'Nailed It'
export const BANDS: { band: Band; color: string }[] = [
  { band: 'Shaky', color: 'bg-level-hard' },
  { band: 'Almost There', color: 'bg-level-medium' },
  { band: 'Nailed It', color: 'bg-level-easy' },
]
export type Report = {
  receivedAt: string
  id: string
  type: 'question' | 'app'
  target: string
  reason: string
  details: string
  pseudonym: string | null
  name: string | null
}
// A rate or average and how many it's from; no value until there's enough to show.
export type Measure = { value: number | null; n: number }
// From each student's first drill on a question in the range (store.py learning()).
export type Learning = {
  students: number
  firstScore: Measure
  // Share of key points hit on first tries: the question's difficulty.
  pointsHit: Measure
  // n is how many students reached Nailed It.
  toNailedIt: Measure
  // From 30 drills by 15 students who drilled other questions too; null below that.
  discrimination: Measure
}
export type QuestionStats = {
  target: string
  seconds: number
  views: number
  students: number
  reveals: number
  drills: number
  averageScore: number | null
  bands: Record<Band, number>
  markedWeak: number
  learning: Learning | null
}
export type Summary = {
  days: number
  since: string
  role: string | null
  roles: { role: string; students: number }[]
  totals: {
    students: number
    newStudents: number
    returning: number
    activeSeconds: number
    questions: number
    drills: number
    aiMessages: number
    mocks: number
    averageScore: number | null
    // Students who practiced: revealed, drilled, studied, ran a mock or asked the AI.
    practicing?: number
  }
  // The same range just before, for growth (newer servers only).
  previous?: {
    since: string
    students: number
    newStudents: number
    activeSeconds: number
    drills: number
    aiMessages: number
    mocks: number
    practicing: number
  }
  // Twelve weeks (Monday, UTC), this one last.
  weekly?: Week[]
  // Each first week's students, and how many were active each week after (0 is that week).
  retention?: { week: string; students: number; active: number[] }[]
  audience?: Audience
  ai?: { surface: string; turns: number }[]
  journey: { step: string; students: number }[]
  daily: { day: string; students: number; seconds: number }[]
  hours: { weekday: number; hour: number; seconds: number; students?: number }[]
  pages: { page: string; seconds: number; views: number; students: number }[]
  questions: QuestionStats[]
  bands: Record<Band, number>
  students: {
    visitor: string
    firstSeen: string
    lastSeen: string
    days: number
    seconds: number
    questions: number
    drills: number
    averageScore: number | null
    role: string | null
    device: string | null
    name: string | null
    // Plain reasons they may be slipping; empty when they aren't.
    atRisk: string[]
  }[]
  reports: Report[]
}
export type Week = {
  week: string
  students: number
  practicing: number
  new: number
  returning: number
  drills: number
  ai: number
  seconds: number
}
// Active today, in the last 7 and 30 days, and everyone ever seen by how long since.
export type Audience = {
  today: number
  week: number
  month: number
  practicingWeek: number
  practicingMonth: number
  averageDaily: number
  everyone: number
  seenWeek: number
  seenMonth: number
  dormant: number
}
export type Event = {
  at: string
  name: string
  page: string
  target: string | null
  value: number | null
  detail: string | null
  label: string | null
}
export type StudentQuestion = {
  target: string
  seconds: number
  views: number
  reveals: number
  drills: number
  averageScore: number | null
  firstScore: number | null
  latestScore: number | null
  bestScore: number | null
  latestBand: Band | null
  bands: Record<Band, number>
  // Per key point, in the question's order: how many drills missed it, and made it only in part.
  missed: number[]
  partial: number[]
  marks: string[]
  // SM-2: when the last drill was, the days until the next review, and when that is.
  review: { at: string; interval: number; easiness: number; dueAt: string } | null
}
export type Student = {
  visitor: string
  name: string | null
  // When the owner last changed their name or role (set_account).
  changedAt: string | null
  firstSeen: string | null
  lastSeen: string | null
  atRisk: string[]
  role: string | null
  device: string | null
  totals: {
    activeSeconds: number
    days: number
    questions: number
    drills: number
    averageScore: number | null
    mocks: number
    mockAverage: number | null
    sessionsStarted: number
    sessionsFinished: number
  }
  daily: { day: string; seconds: number }[]
  questions: StudentQuestion[]
  concepts: { lesson: string; concept: string; status: 'understood' | 'shaky'; at: string }[]
  mocks: { at: string; average: number | null }[]
  events: Event[]
  reports: Report[]
  // The owner's changes to their name and role, newest first.
  changes: {
    at: string
    nameBefore: string | null
    roleBefore: string | null
    name: string | null
    role: string | null
  }[]
}

export const PAGE_LABEL: Record<string, string> = {
  'question-bank': 'Questions',
  coaching: 'Study sessions',
  'mock-interviews': 'Mock interviews',
  'report-card': 'Home',
  path: 'Path',
  'resume-builder': 'Resume Builder',
  coach: 'AI Coach',
  ask: 'Ask',
  books: 'Books',
  'practice-tools': 'Practice tools',
  'paper-lbo': 'Paper LBO',
  networking: 'Networking',
}
export const AI_SURFACE: Record<string, string> = {
  ask: 'Ask',
  coach: 'Drill coach',
  study: 'Study sessions',
  mock: 'Mock interviews',
  resume: 'Resume Builder',
}
const AI_LABEL: Record<string, string> = {
  ask: 'Ask',
  coach: 'the drill coach',
  study: 'a study session',
  mock: 'a mock interview',
  resume: 'the Resume Builder',
}
export const REASON_LABEL: Record<string, string> = Object.fromEntries(
  [...REASONS.question, ...REASONS.app].map(([id, label]) => [id, label]),
)

export function duration(seconds: number) {
  const h = Math.floor(seconds / 3600)
  const m = Math.floor((seconds % 3600) / 60)
  return h ? `${h}h\u00a0${m}m` : m ? `${m}m` : `${seconds}s`
}
export const day = (iso: string) =>
  new Date(iso.length === 10 ? `${iso}T00:00:00Z` : iso).toLocaleDateString('en-US', {
    month: 'short',
    day: 'numeric',
    timeZone: 'UTC',
  })
export function ago(iso: string) {
  const minutes = Math.round((Date.now() - Date.parse(iso)) / 60_000)
  return minutes < 60
    ? `${Math.max(1, minutes)}m\u00a0ago`
    : minutes < 1440
      ? `${Math.round(minutes / 60)}h\u00a0ago`
      : day(iso)
}
export const score = (n: number | null) => (n === null ? '—' : `${n.toFixed(1)}/10`)
// Whole days since a moment; negative before it.
export const daysSince = (iso: string) => Math.floor((Date.now() - Date.parse(iso)) / 86_400_000)
// The name they gave, else the start of their browser ID.
export const studentName = (id: string | null, name?: string | null) =>
  name || (id ? `Student ${id.slice(0, 6)}` : 'Unknown student')

// Reads and writes ride the owner's session cookie (resume-builder/server.py signed_in()).
export async function ownerGet<T>(path: string): Promise<{ status: number; data?: T }> {
  try {
    const response = await fetch(path, {
      credentials: 'same-origin',
      cache: 'no-store',
      redirect: 'error',
    })
    return response.ok
      ? { status: 200, data: (await response.json()) as T }
      : { status: response.status }
  } catch {
    return { status: 0 }
  }
}
export async function ownerPost(path: string, body: unknown) {
  try {
    const response = await fetch(path, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
      credentials: 'same-origin',
      redirect: 'error',
    })
    return response.status
  } catch {
    return 0
  }
}

// The app's own question data, to name each question and its topic: loaded with this page only.
type Catalog = {
  byNumber: (n: string) => (QuestionInfo & { keyPoints?: string[] }) | undefined
  topicOf: (n: string) => string
  lessonTitle: (id: string) => string
  conceptTitle: (id: string) => string
}
export function useCatalog() {
  const [catalog, setCatalog] = useState<Catalog | null>(null)
  useEffect(() => {
    let live = true
    void Promise.all([
      import('@/data/questionIndex'),
      import('@/data/sessions'),
      import('@/data/syllabus'),
      import('@/data/rubrics'),
    ]).then(([q, sessions, syllabus, rubrics]) => {
      if (!live) return
      setCatalog({
        byNumber: (n) => {
          const x = q.questionByNumber(n)
          return x ? rubrics.withKeyPoints(x) : undefined
        },
        topicOf: (n) => {
          const x = q.questionByNumber(n)
          const chapter = x && (q.chapterOf(x) as Chapter | undefined)
          return chapter ? CHAPTER_SHORT[chapter] : 'Other'
        },
        lessonTitle: (id) => sessions.findLesson(id)?.lesson.title ?? id,
        conceptTitle: (id) => syllabus.conceptTitle(id) ?? id,
      })
    })
    return () => {
      live = false
    }
  }, [])
  return catalog
}

// Rows grouped by topic, with time, drills, average score and bands; weakest first where scored.
export type TopicStats = {
  topic: string
  questions: number
  seconds: number
  drills: number
  averageScore: number | null
  bands: Record<Band, number>
}
export function byTopic(
  rows: {
    target: string
    seconds: number
    drills: number
    averageScore: number | null
    bands: Record<Band, number>
  }[],
  topicOf: (n: string) => string,
): TopicStats[] {
  const topics = new Map<string, TopicStats & { scoreSum: number }>()
  for (const r of rows) {
    const name = topicOf(r.target)
    const t = topics.get(name) ?? {
      topic: name,
      questions: 0,
      seconds: 0,
      drills: 0,
      averageScore: null,
      bands: { Shaky: 0, 'Almost There': 0, 'Nailed It': 0 },
      scoreSum: 0,
    }
    t.questions += 1
    t.seconds += r.seconds
    t.drills += r.drills
    if (r.averageScore !== null) t.scoreSum += r.averageScore * r.drills
    for (const b of BANDS) t.bands[b.band] += r.bands[b.band]
    topics.set(name, t)
  }
  return [...topics.values()]
    .map(({ scoreSum, ...t }) => ({
      ...t,
      averageScore: t.drills ? Math.round((scoreSum / t.drills) * 10) / 10 : null,
    }))
    .sort((a, b) => (a.averageScore ?? 11) - (b.averageScore ?? 11) || b.seconds - a.seconds)
}

export function describe(e: Event, catalog: Catalog | null) {
  const name = e.target ?? PAGE_LABEL[e.page] ?? e.page
  switch (e.name) {
    case 'view':
      return `${duration(e.value ?? 0)} on ${name}`
    case 'reveal':
      return `Revealed the answer to ${e.target}`
    case 'mark':
      return e.detail === 'starred'
        ? `${e.value ? 'Starred' : 'Unstarred'} ${e.target}`
        : `${e.value ? 'Marked' : 'Cleared'} ${e.target} ${e.detail === 'weak' ? 'Weak' : 'Mastered'}`
    case 'drill':
      return `Drilled ${e.target}: ${e.detail}${e.value !== null ? ` (${e.value}/10)` : ''}${e.page === 'mock-interviews' ? ', in a mock interview' : ''}`
    case 'concept':
      return `${catalog?.conceptTitle(e.label ?? '') ?? e.label}: ${e.detail === 'understood' ? 'understood' : 'shaky'}`
    case 'ai':
      return `AI turn in ${AI_LABEL[e.detail ?? ''] ?? 'the AI Coach'}`
    case 'session':
      return `${e.detail === 'finish' ? 'Finished' : 'Started'} the study session ${catalog?.lessonTitle(e.target ?? '') ?? e.target}`
    case 'mock':
      return e.detail === 'finish'
        ? `Finished a mock interview, average ${((e.value ?? 0) / 10).toFixed(1)}/10`
        : 'Started a mock interview'
    default:
      return e.name
  }
}
