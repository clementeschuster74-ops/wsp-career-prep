import { useSyncExternalStore } from 'react'

import { CHAPTERS, type Chapter } from './curriculum'
import { outOf10, type PointResult, type Verdict } from './drill'
import type { PlanReply } from './planSchema'
import {
  DIFFICULTIES,
  SCORE_BANDS,
  type Difficulty,
  type Question,
  type ScoreBand,
  type Tag,
} from './questionMeta'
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
  // The student's private note on a question, by question id.
  notes: Record<string, string>
  // Questions the student wrote themselves (MY-1, MY-2…), by id; never part of the bank.
  mine: Record<string, MyQuestion>
  // Study sets: named lists of questions (bank or their own) to work through in order, by id.
  sets: Record<string, StudySet>
  // The actions not dated anywhere above, oldest first, the last KEEP_LOG of them.
  log: Activity[]
}

// One logged action on a question (or a set, for set-delete): stars, tags, notes, answers read,
// set changes and deleted own questions. Drills, study, mocks, the test, the plan, own questions
// and sets already carry their own times, so they aren't logged again.
export const ACTIVITY = [
  'star',
  'unstar',
  'mastered',
  'weak',
  'untag',
  'note',
  'reveal',
  'set-add',
  'set-remove',
  'set-delete',
  'mine-delete',
] as const
export type Activity = { at: number; type: (typeof ACTIVITY)[number]; id: string; set?: string }

// A question the student added: shown and practiced like a bank question, kept out of readiness.
export type MyQuestion = {
  id: string
  number: string
  q: string
  a: string
  keyPoints: string[]
  difficulty: Difficulty
  // Also listed in this topic, when they chose one.
  topic?: Chapter
  at: number
}
export type StudySet = { id: string; name: string; items: string[]; at: number; by?: 'ai' }

// What a note, a question and a set may hold.
export const LIMITS = { note: 2000, prompt: 500, answer: 8000, keyPoints: 5, point: 200, name: 60 }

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
  notes: {},
  mine: {},
  sets: {},
  log: [],
}

const KEY = 'question-progress'

const record = (x: unknown): Record<string, unknown> =>
  x && typeof x === 'object' && !Array.isArray(x) ? (x as Record<string, unknown>) : {}
const text = (x: unknown, max: number) => (typeof x === 'string' ? x.slice(0, max) : '')
// Saved or restored own questions, notes and sets, keeping only well-formed entries.
function readMine(x: unknown): Record<string, MyQuestion> {
  const out: Record<string, MyQuestion> = {}
  for (const [id, raw] of Object.entries(record(x))) {
    const m = record(raw)
    const q = text(m.q, LIMITS.prompt).trim()
    const difficulty = DIFFICULTIES.find((d) => d.id === m.difficulty)?.id
    if (!/^my-\d+$/.test(id) || m.id !== id || !q || !difficulty) continue
    out[id] = {
      id,
      number: `MY-${id.slice(3)}`,
      q,
      a: text(m.a, LIMITS.answer),
      keyPoints: (Array.isArray(m.keyPoints) ? m.keyPoints : [])
        .map((p) => text(p, LIMITS.point).trim())
        .filter(Boolean)
        .slice(0, LIMITS.keyPoints),
      difficulty,
      ...(CHAPTERS.includes(m.topic as Chapter) ? { topic: m.topic as Chapter } : {}),
      at: Number(m.at) || 0,
    }
  }
  return out
}
const readNotes = (x: unknown) =>
  Object.fromEntries(
    Object.entries(record(x))
      .map(([id, n]) => [id, text(n, LIMITS.note)])
      .filter(([, n]) => n.trim()),
  )
function readSets(x: unknown): Record<string, StudySet> {
  const out: Record<string, StudySet> = {}
  for (const [id, raw] of Object.entries(record(x))) {
    const s = record(raw)
    const name = text(s.name, LIMITS.name).trim()
    if (s.id !== id || !name || !Array.isArray(s.items)) continue
    const items = [...new Set(s.items.filter((i): i is string => typeof i === 'string'))]
    out[id] = { id, name, items, at: Number(s.at) || 0, ...(s.by === 'ai' ? { by: 'ai' } : {}) }
  }
  return out
}
const KEEP_LOG = 500
function readLog(x: unknown): Activity[] {
  return (Array.isArray(x) ? x : [])
    .flatMap((raw) => {
      const e = record(raw)
      const at = Number(e.at)
      const type = ACTIVITY.find((t) => t === e.type)
      const id = text(e.id, 80)
      const set = text(e.set, 80)
      return at > 0 && type && id ? [{ at, type, id, ...(set ? { set } : {}) }] : []
    })
    .slice(-KEEP_LOG)
}

// Saved progress (or a restored backup) as Progress, every part checked.
function read(saved: Record<string, unknown> & Partial<Progress>): Progress {
  return {
    starred: record(saved.starred) as Progress['starred'],
    tags: record(saved.tags) as Progress['tags'],
    drills: record(saved.drills) as Progress['drills'],
    focus: record(saved.focus) as Progress['focus'],
    sessions: record(saved.sessions) as Progress['sessions'],
    conversations: record(saved.conversations) as Progress['conversations'],
    mocks: record(saved.mocks) as Progress['mocks'],
    placement: Array.isArray(saved.placement?.items) ? saved.placement : undefined,
    plan: Array.isArray(saved.plan?.weeks) ? saved.plan : undefined,
    notes: readNotes(saved.notes),
    mine: readMine(saved.mine),
    sets: readSets(saved.sets),
    log: readLog(saved.log),
  }
}

function load(): Progress {
  try {
    return read(record(JSON.parse(localStorage.getItem(KEY) ?? '')))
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

// The log with one more action.
const logged = (type: Activity['type'], id: string, set?: string) => ({
  log: [...progress.log, { at: Date.now(), type, id, ...(set ? { set } : {}) }].slice(-KEEP_LOG),
})

export function toggleStar(id: string) {
  const { [id]: was, ...rest } = progress.starred
  update({
    ...progress,
    starred: was ? rest : { ...rest, [id]: true },
    ...logged(was ? 'unstar' : 'star', id),
  })
}

// Tags a question Mastered or Weak (replacing the other), or clears the tag it already has.
export function toggleTag(id: string, tag: Tag) {
  const { [id]: was, ...rest } = progress.tags
  const cleared = was === tag
  update({
    ...progress,
    tags: cleared ? rest : { ...rest, [id]: tag },
    ...logged(cleared ? 'untag' : tag, id),
  })
}

// An answer revealed; showing the same one again within a minute isn't another read.
export function recordReveal(id: string) {
  const last = progress.log.at(-1)
  if (last?.type === 'reveal' && last.id === id && Date.now() - last.at < 60_000) return
  update({ ...progress, ...logged('reveal', id) })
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

// Clears everything (tests, the reviewers' demo menu, and Reset on Progress).
export const resetProgress = () => update(EMPTY)

// A backup of everything here as a JSON file's text, and reading one back: a file that isn't a
// backup from this app throws, so nothing changes until a good one is restored.
const BACKUP = 'wsp-interview-prep-progress'
export const backupText = () =>
  JSON.stringify({ kind: BACKUP, version: 1, savedAt: new Date().toISOString(), progress }, null, 2)
export function readBackup(json: string): { progress: Progress; savedAt?: string } {
  let file: Record<string, unknown>
  try {
    file = record(JSON.parse(json))
  } catch {
    file = {}
  }
  if (file.kind !== BACKUP || file.version !== 1)
    throw new Error('This file isn’t a backup from Wall Street Prep Interview Prep.')
  return { progress: read(record(file.progress)), savedAt: text(file.savedAt, 40) || undefined }
}
export const restoreBackup = (json: string) => update(readBackup(json).progress)

export const noteOf = (id: string): string | undefined => progress.notes[id]

// A private note on a question; an empty one is removed.
export function setNote(id: string, note: string) {
  const { [id]: _was, ...rest } = progress.notes
  const kept = note.slice(0, LIMITS.note)
  update({
    ...progress,
    notes: kept.trim() ? { ...rest, [id]: kept } : rest,
    ...logged('note', id),
  })
}

// Adds or edits one of the student's own questions; a new one takes the next number.
export function saveMine(draft: Omit<MyQuestion, 'id' | 'number' | 'at'> & { id?: string }) {
  const next = Math.max(0, ...Object.keys(progress.mine).map((id) => Number(id.slice(3)))) + 1
  const id = draft.id ?? `my-${next}`
  const saved = readMine({ [id]: { ...draft, id, at: progress.mine[id]?.at ?? Date.now() } })[id]
  if (!saved) throw new Error('A question needs its wording and a difficulty.')
  update({ ...progress, mine: { ...progress.mine, [id]: saved } })
  return saved
}

// The student's own questions as bank questions (no study session covers them), by number. The
// same objects until they change, so lists and the open question compare equal.
let own: [Progress['mine'], Question[]] = [{}, []]
export function ownQuestions(mine: Progress['mine']): Question[] {
  if (own[0] !== mine)
    own = [
      mine,
      Object.values(mine)
        .map((m) => ({ ...m, lesson: '' }))
        .sort((x, y) => Number(x.id.slice(3)) - Number(y.id.slice(3))),
    ]
  return own[1]
}
export const ownQuestion = (id: string) => ownQuestions(progress.mine).find((x) => x.id === id)
export const isOwn = (x: Pick<Question, 'id'>) => x.id.startsWith('my-')

// Deletes one of the student's own questions, and everything kept about it.
export function deleteMine(id: string) {
  const drop = <T>(xs: Record<string, T>) => {
    const { [id]: _gone, ...rest } = xs
    return rest
  }
  update({
    ...progress,
    mine: drop(progress.mine),
    notes: drop(progress.notes),
    starred: drop(progress.starred),
    tags: drop(progress.tags),
    drills: drop(progress.drills),
    sets: Object.fromEntries(
      Object.entries(progress.sets).map(([k, s]) => [
        k,
        { ...s, items: s.items.filter((i) => i !== id) },
      ]),
    ),
    log: logged('mine-delete', id).log.filter((e) => e.id !== id || e.type === 'mine-delete'),
  })
}

// Study sets: make one (optionally with its questions, as the AI's are), rename it, delete it, and
// add or remove a question (added at the end).
export function saveSet(set: { id?: string; name: string; items?: string[]; by?: 'ai' }) {
  const id = set.id ?? newConversation().id
  const was = progress.sets[id]
  const saved = readSets({
    [id]: { ...was, ...set, id, items: set.items ?? was?.items ?? [], at: was?.at ?? Date.now() },
  })[id]
  if (!saved) throw new Error('A set needs a name.')
  update({ ...progress, sets: { ...progress.sets, [id]: saved } })
  return saved
}
export function deleteSet(id: string) {
  const { [id]: _gone, ...rest } = progress.sets
  update({ ...progress, sets: rest, ...logged('set-delete', id) })
}
export function toggleInSet(setId: string, questionId: string) {
  const set = progress.sets[setId]
  if (!set) return
  const had = set.items.includes(questionId)
  const items = had ? set.items.filter((i) => i !== questionId) : [...set.items, questionId]
  update({
    ...progress,
    sets: { ...progress.sets, [setId]: { ...set, items } },
    ...logged(had ? 'set-remove' : 'set-add', questionId, setId),
  })
}
// Sets, newest first.
export const setsByDate = (p: Progress) => Object.values(p.sets).sort((a, b) => b.at - a.at)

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

export const currentProgress = () => progress
export const useProgress = () => useSyncExternalStore(subscribe, currentProgress)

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
