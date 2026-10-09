import { useSyncExternalStore } from 'react'

import { outOf10, type PointResult, type Verdict } from './drill'
import type { PlanReply } from './planSchema'
import { SCORE_BANDS, type ScoreBand, type Tag } from './questionMeta'
import type { SessionStatus } from './syllabus'

// The student's own Question Bank data: stars and tags, questions they added to Focus Areas
// themselves, and every drill's result (what Focus Areas is built from). Kept in localStorage for
// the prototype; it would live on the account later.

// One finished drill: the verdict, how each scored key point went (in key point order), whether
// they needed teaching first, and the wording they were asked.
export type Attempt = {
  at: number
  verdict: Verdict
  points: PointResult[]
  helped?: boolean
  wording?: string
  // What it missed, in a sentence, when the AI scored it.
  takeaway?: string
}
// Per question: the latest verdict, the wordings drilled so far (so drills rotate), and the last
// few attempts, oldest first.
export type DrillRecord = { verdict: Verdict; at: number; asked?: string[]; attempts?: Attempt[] }
export type Progress = {
  starred: Record<string, true>
  // Each question's Mastered or Weak tag, set by the student; separate from its score.
  tags: Record<string, Tag>
  drills: Record<string, DrillRecord>
  // Added to Focus Areas by the student, with when.
  focus: Record<string, number>
  // Study sessions: how each concept went in each session's quick checks.
  sessions: Record<string, Record<string, { status: SessionStatus; at: number }>>
  // Study session conversations, by id: each time the student studied a session, saved like a
  // chat so it can be reopened and continued.
  conversations: Record<string, Conversation>
  // Mock interviews, by id.
  mocks: Record<string, MockInterview>
  // The latest placement test and the study plan built from it (data/placement, data/plan).
  placement?: Placement
  plan?: StudyPlan
}

// A placement test: the role it's for, its questions (ids) in the order asked, when it started
// and finished, and how many answers the local rules scored (AI wasn't available). The answers
// themselves are ordinary drills saved since it started.
export type Placement = {
  role: string
  items: string[]
  startedAt: number
  finishedAt?: number
  byRules: number
}
// The weeks up to the interview, made for this role, date and weekly goal, starting `start`
// (YYYY-MM-DD), by DeepSeek or by the local rules.
export type StudyPlan = PlanReply & {
  role: string
  interviewDate: string
  weeklyGoal: number
  start: string
  createdAt: number
  by: 'ai' | 'rules'
}

// One mock interview: its setup, the transcript and scored answers of each round, and the
// end-of-interview assessment once it's done.
export type MockAnswer = {
  number: string
  asked: string
  score: number
  takeaway: string
}
// A turn in the setup conversation: the student, the coordinator (a line, then its question in
// bold, then a note), or a question they answered from its options.
export type SetupTurn =
  | { from: 'student'; text: string }
  | { from: 'agent'; text?: string; bold?: string; after?: string }
  | { from: 'answered'; question: string; answer: string; skipped?: boolean }

export type MockInterview = {
  id: string
  role: string
  setup: { mix: string; topics: string[]; source: string; difficulty: string; length: string }
  // How it was set up: the coordinator's conversation, shown above the interview.
  setupTurns?: SetupTurn[]
  startedAt: number
  updatedAt: number
  done: boolean
  // The question being asked now (and whether its follow-up is out), and the difficulty aimed for.
  current?: { number: string; asked: string; followUp: boolean }
  target: string
  rounds: { turns: { from: 'coach' | 'student'; text: string }[]; answers: MockAnswer[] }[]
  summary?: { overall: string; strengths: string[]; improve: string[] }
}

// One conversation in a study session: the transcript, where it began (on its own, from Focus
// Areas on a concept, or in place right after drilling a question), the concept it's on, and the
// concepts whose quick check finished in it.
export type Conversation = {
  id: string
  lessonId: string
  startedAt: number
  updatedAt: number
  origin:
    { kind: 'session' } | { kind: 'focus'; concept: string } | { kind: 'drill'; number: string }
  messages: { from: 'coach' | 'student'; text: string }[]
  current: string | null
  covered: string[]
}
const EMPTY: Progress = {
  starred: {},
  tags: {},
  drills: {},
  focus: {},
  sessions: {},
  conversations: {},
  mocks: {},
}

const KEY = 'question-progress'

function load(): Progress {
  try {
    const saved = JSON.parse(localStorage.getItem(KEY) ?? '')
    return {
      starred: saved.starred ?? {},
      tags: saved.tags ?? {},
      drills: saved.drills ?? {},
      focus: saved.focus ?? {},
      sessions: saved.sessions ?? {},
      conversations: saved.conversations ?? {},
      mocks: saved.mocks ?? {},
      placement: Array.isArray(saved.placement?.items) ? saved.placement : undefined,
      plan: Array.isArray(saved.plan?.weeks) ? saved.plan : undefined,
    }
  } catch {
    return EMPTY
  }
}

let progress = load()
const listeners = new Set<() => void>()

function update(next: Progress) {
  progress = next
  try {
    localStorage.setItem(KEY, JSON.stringify(next))
  } catch {
    // Storage can be blocked; progress still applies for this visit.
  }
  listeners.forEach((l) => l())
}

const subscribe = (listener: () => void) => {
  listeners.add(listener)
  return () => listeners.delete(listener)
}

export function toggleStar(id: string) {
  const { [id]: was, ...rest } = progress.starred
  update({ ...progress, starred: was ? rest : { ...rest, [id]: true } })
}

// Tags a question Mastered or Weak (replacing the other), or clears the tag it already has.
export function toggleTag(id: string, tag: Tag) {
  const { [id]: was, ...rest } = progress.tags
  update({ ...progress, tags: was === tag ? rest : { ...rest, [id]: tag } })
}

export function toggleFocus(id: string) {
  const { [id]: was, ...rest } = progress.focus
  update({ ...progress, focus: was ? rest : { ...rest, [id]: Date.now() } })
}

export function recordSessionConcept(lessonId: string, concept: string, status: SessionStatus) {
  const was = progress.sessions[lessonId] ?? {}
  update({
    ...progress,
    sessions: {
      ...progress.sessions,
      [lessonId]: { ...was, [concept]: { status, at: Date.now() } },
    },
  })
}

const KEEP_ATTEMPTS = 6

export function recordDrill(
  id: string,
  result: { verdict: Verdict; points?: PointResult[]; helped?: boolean; takeaway?: string },
  wording?: string,
) {
  const was = progress.drills[id]
  const before = was?.asked ?? []
  const asked = wording ? [...before.filter((w) => w !== wording), wording] : before
  const at = Date.now()
  const attempt: Attempt = {
    at,
    verdict: result.verdict,
    points: result.points ?? [],
    ...(result.helped ? { helped: true } : {}),
    ...(result.takeaway ? { takeaway: result.takeaway } : {}),
    ...(wording ? { wording } : {}),
  }
  const attempts = [...(was?.attempts ?? []), attempt].slice(-KEEP_ATTEMPTS)
  update({
    ...progress,
    drills: { ...progress.drills, [id]: { verdict: result.verdict, at, asked, attempts } },
  })
}

export const drillHistory = (id: string) => progress.drills[id]

// From the latest saved test, so answers scored late (AI replies arrive after the next question)
// don't overwrite each other.
export const savePlacement = (next: (current: Placement | undefined) => Placement) =>
  update({ ...progress, placement: next(progress.placement) })
export const savePlan = (plan: StudyPlan) => update({ ...progress, plan })

// Clears everything (tests, and the reviewers' demo menu).
export const resetProgress = () => update(EMPTY)

// Replaces everything at once (demo progress for reviewers; see data/demo).
export const replaceProgress = (next: Progress) => update(next)

// Saves a study conversation (new or continued), stamped with when. Reopening one without
// changing it isn't activity, so it keeps its time.
export function saveConversation(c: Omit<Conversation, 'updatedAt'>) {
  const was = progress.conversations[c.id]
  const content = (x: Omit<Conversation, 'updatedAt'>) =>
    JSON.stringify([x.messages, x.current, x.covered])
  if (was && content(was) === content(c)) return
  const saved = { ...c, updatedAt: Date.now() }
  update({ ...progress, conversations: { ...progress.conversations, [c.id]: saved } })
}

// A study session's conversations, most recent first.
export const conversationsFor = (p: Progress, lessonId: string) =>
  Object.values(p.conversations)
    .filter((c) => c.lessonId === lessonId)
    .sort((a, b) => b.updatedAt - a.updatedAt)

// The conversation to resume when a session opens: the latest one, unless it finished every
// concept or is more than a week old (then a new one starts, opening on where they left off).
const WEEK = 7 * 24 * 60 * 60 * 1000
export function conversationToResume(lessonId: string) {
  const latest = conversationsFor(progress, lessonId)[0]
  return latest && latest.current !== 'done' && Date.now() - latest.updatedAt < WEEK
    ? latest
    : undefined
}

export const conversationById = (id: string): Conversation | undefined => progress.conversations[id]

// Where a conversation began, in a few words.
export const originLabel = (c: Conversation) =>
  c.origin.kind === 'drill'
    ? `from drill ${c.origin.number}`
    : c.origin.kind === 'focus'
      ? 'from Progress'
      : 'started in Study'

// Saves a mock interview as it goes, stamped with when.
export function saveMock(m: Omit<MockInterview, 'updatedAt'>) {
  update({ ...progress, mocks: { ...progress.mocks, [m.id]: { ...m, updatedAt: Date.now() } } })
}
export const mockById = (id: string): MockInterview | undefined => progress.mocks[id]
// Mock interviews, most recent first.
export const mocksByDate = (p: Progress) =>
  Object.values(p.mocks).sort((a, b) => b.updatedAt - a.updatedAt)

// A mock interview's short name, for lists (kept here, light, so the sidebar and search needn't
// load the interview data).
const MIX_NAME: Record<string, string> = {
  full: 'Full interview',
  technical: 'Technical',
  behavioral: 'Behavioral & fit',
}
const LENGTH_NAME: Record<string, string> = {
  quick: 'Quick round',
  interview: 'Standard length',
  superday: 'Superday',
}
export const mockTitle = (m: MockInterview) =>
  m.setup.length === 'superday'
    ? `Superday · ${MIX_NAME[m.setup.mix]}`
    : `${m.setup.topics.length ? m.setup.topics.join(', ') : MIX_NAME[m.setup.mix]} · ${LENGTH_NAME[m.setup.length]}`

// A new conversation's id and start time.
export const newConversation = () => ({
  id: `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 7)}`,
  startedAt: Date.now(),
})

export const useProgress = () => useSyncExternalStore(subscribe, () => progress)

// How a question's latest drill scored, out of 10 ("7/10"). Drills saved before scores were kept per
// key point have no score to show; drilling again gives one. Undefined when it hasn't been drilled.
export function scoreLabel(record?: DrillRecord) {
  if (!record) return undefined
  const score = lastScore(record)
  return score === undefined ? 'Not scored' : `${score}/10`
}

// The latest drill's score out of 10, when there is one.
export function lastScore(record?: DrillRecord) {
  const last = record?.attempts?.at(-1)
  return last?.points.length ? outOf10(last.points, last.helped) : undefined
}

// Which score band a question falls in, for the Question Bank's Score filter.
export function scoreBandOf(record?: DrillRecord): ScoreBand {
  const score = lastScore(record)
  if (score === undefined) return 'none'
  return SCORE_BANDS.find((b) => score >= b.min && score <= b.max)!.id
}
