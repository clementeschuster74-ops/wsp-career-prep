import { useSyncExternalStore } from 'react'

import { CHAPTERS, type Chapter } from './names'
import { outOf10, type Delivery, type PointResult, type Verdict } from './drill'
import { PLAN_MOCKS, type PlanReply } from './planSchema'
import { track, trackQuestion } from '@/lib/analytics'
import {
  DIFFICULTIES,
  bandLabel,
  bandOf,
  type Difficulty,
  type Question,
  type ScoreBand,
  type Tag,
} from './questionMeta'
import type { BuiltReply } from './builtSchema'
import type { SessionStatus, SyllabusItem } from './syllabus'
import merged from './merged.json'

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
  // They took a hint, so it's Almost There at best.
  hinted?: boolean
  wording?: string
  // What it missed, in a sentence, when the AI scored it.
  takeaway?: string
  // How the answer was built (against its framework), when the AI judged it.
  delivery?: Delivery
  // The merged question it was drilled on (data/merged.json): its key points were that
  // question's, so it counts for the score but not for concepts.
  from?: string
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
  // Achievements earned, by id (data/badges), with when. Kept once earned; never part of readiness.
  badges: Record<string, { at: number }>
  // Daily brain teasers finished, keyed "<game>:<YYYY-MM-DD>" (data/games); the first result for a
  // day stays.
  games: Record<string, GameResult>
  // How much was practiced each local day ("YYYY-MM-DD"), counted as it happens: drills and quick
  // checks keep only their latest times, so the days can't all be worked out from those later
  // (data/activity). Missing from progress saved before it was counted.
  activity?: Record<string, { answered: number; concepts: number }>
}
export type GameResult = { at: number; solved: boolean; mistakes: number }

// One logged action on a question (or a set, for set-delete): stars, tags, notes, answers read,
// set changes and deleted own questions. Drills, study, mocks, the test, the plan, own questions
// and sets already carry their own times, so they aren't logged again.
const ACTIVITY = [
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
type Activity = { at: number; type: (typeof ACTIVITY)[number]; id: string; set?: string }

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
  // Written by the AI for a session the student built (saveBuilt), not typed by them.
  by?: 'ai'
  at: number
}
// A session the student built from a topic ("Build your own session"): the set is the session, its
// name the title and its items the AI's questions; this is what the tutor teaches from.
export type BuiltSession = { topic: string; intro: string; concepts: SyllabusItem[] }
export type StudySet = {
  id: string
  name: string
  items: string[]
  at: number
  by?: 'ai'
  session?: BuiltSession
}

// What a note, a question and a set may hold.
export const LIMITS = { note: 2000, prompt: 500, answer: 8000, keyPoints: 5, point: 200, name: 60 }
const KEEP_ATTEMPTS = 6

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
type MockAnswer = {
  number: string
  asked: string
  score: number
  takeaway: string
  // How the answer was built, when the interviewer judged it.
  delivery?: Delivery
}
// A turn in the setup conversation: the student, the coordinator (a line, then its question in
// bold, then a note), or a question they answered from its options.
export type SetupTurn =
  | { from: 'student'; text: string }
  | { from: 'agent'; text?: string; bold?: string; after?: string }
  | { from: 'answered'; question: string; answer: string; skipped?: boolean }

// A mock built from a fixed list of questions (by number), and what to call it.
export type MockList = { name: string; numbers: string[] }

export type MockInterview = {
  id: string
  role: string
  setup: {
    mix: string
    topics: string[]
    source: string
    difficulty: string
    length: string
    // A Coffee chat or Resume story (see mock.ts FORMATS), and the suggested interview it began as.
    format?: string
    from?: string
    list?: MockList
  }
  // How it was set up: the coordinator's conversation, shown above the interview.
  setupTurns?: SetupTurn[]
  startedAt: number
  updatedAt: number
  done: boolean
  // The question being asked now (and whether its follow-up is out), and the difficulty aimed for.
  // `at`: when it was asked, for the answer clock.
  current?: { number: string; asked: string; followUp: boolean; at?: number }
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
  badges: {},
  games: {},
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
      ...(m.by === 'ai' ? { by: 'ai' as const } : {}),
      at: Number(m.at) || 0,
    }
  }
  return out
}
// A typed note is capped at LIMITS.note, but merged questions' notes are joined whole (up to six
// questions' worth), so a saved note may run longer.
const NOTE_KEPT = LIMITS.note * 10
const readNotes = (x: unknown) =>
  Object.fromEntries(
    Object.entries(record(x))
      .map(([id, n]) => [id, text(n, NOTE_KEPT)])
      .filter(([, n]) => n.trim()),
  )
function readSets(x: unknown): Record<string, StudySet> {
  const out: Record<string, StudySet> = {}
  for (const [id, raw] of Object.entries(record(x))) {
    const s = record(raw)
    const name = text(s.name, LIMITS.name).trim()
    if (s.id !== id || !name || !Array.isArray(s.items)) continue
    const items = [...new Set(s.items.filter((i): i is string => typeof i === 'string'))]
    const session = readSession(s.session)
    out[id] = {
      id,
      name,
      items,
      at: Number(s.at) || 0,
      ...(s.by === 'ai' ? { by: 'ai' } : {}),
      ...(session ? { session } : {}),
    }
  }
  return out
}
// A built session's teaching plan, keeping only well-formed concepts; none at all is no session.
function readSession(x: unknown): BuiltSession | null {
  const s = record(x)
  const concepts = (Array.isArray(s.concepts) ? s.concepts : [])
    .map((raw) => {
      const c = record(raw)
      return { id: text(c.id, 100), title: text(c.title, 200).trim(), goal: text(c.goal, 1000) }
    })
    .filter((c) => c.id && c.title)
    .slice(0, 12)
  return concepts.length
    ? { topic: text(s.topic, 200), intro: text(s.intro, 1000), concepts }
    : null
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

const string = (x: unknown): x is string => typeof x === 'string'
const number = (x: unknown): x is number => typeof x === 'number' && Number.isFinite(x)
const strings = (x: unknown): x is string[] => Array.isArray(x) && x.every(string)
const optional = (x: unknown, ok: (x: unknown) => boolean) => x === undefined || ok(x)
const verdict = (x: unknown): x is Verdict => x === 'ready' || x === 'almost' || x === 'needs-work'
const point = (x: unknown): x is PointResult => x === 'hit' || x === 'partial' || x === 'missed'
const list = (x: unknown, ok: (x: unknown) => boolean) => Array.isArray(x) && x.every(ok)
function entries<T>(x: unknown, ok: (x: unknown) => x is T): Record<string, T> {
  return Object.fromEntries(
    Object.entries(record(x)).filter((entry): entry is [string, T] => ok(entry[1])),
  )
}
const attempt = (raw: unknown): raw is Attempt => {
  const x = record(raw)
  return (
    number(x.at) &&
    verdict(x.verdict) &&
    list(x.points, point) &&
    optional(x.helped, (v) => typeof v === 'boolean') &&
    optional(x.hinted, (v) => typeof v === 'boolean') &&
    optional(x.wording, string) &&
    optional(x.takeaway, string) &&
    optional(x.delivery, (v) => v === 'pass' || v === 'fail') &&
    optional(x.from, string)
  )
}
const drill = (raw: unknown): raw is DrillRecord => {
  const x = record(raw)
  return (
    verdict(x.verdict) &&
    number(x.at) &&
    optional(x.asked, strings) &&
    optional(x.attempts, (v) => list(v, attempt))
  )
}
const session = (raw: unknown): raw is { status: SessionStatus; at: number } => {
  const x = record(raw)
  return (x.status === 'understood' || x.status === 'shaky') && number(x.at)
}
const message = (raw: unknown) => {
  const x = record(raw)
  return (x.from === 'coach' || x.from === 'student') && string(x.text)
}
const conversation = (raw: unknown): raw is Conversation => {
  const x = record(raw),
    origin = record(x.origin)
  return (
    string(x.id) &&
    string(x.lessonId) &&
    number(x.startedAt) &&
    number(x.updatedAt) &&
    (origin.kind === 'session' ||
      (origin.kind === 'focus' && string(origin.concept)) ||
      (origin.kind === 'drill' && string(origin.number))) &&
    list(x.messages, message) &&
    (x.current === null || string(x.current)) &&
    strings(x.covered)
  )
}
const setupTurn = (raw: unknown) => {
  const x = record(raw)
  return x.from === 'student'
    ? string(x.text)
    : x.from === 'agent'
      ? optional(x.text, string) && optional(x.bold, string) && optional(x.after, string)
      : x.from === 'answered' &&
        string(x.question) &&
        string(x.answer) &&
        optional(x.skipped, (v) => typeof v === 'boolean')
}
const mock = (raw: unknown): raw is MockInterview => {
  const x = record(raw),
    setup = record(x.setup)
  return (
    string(x.id) &&
    string(x.role) &&
    number(x.startedAt) &&
    number(x.updatedAt) &&
    typeof x.done === 'boolean' &&
    string(x.target) &&
    // Stored mock setup strings include legacy values such as difficulty 'mixed'.
    ['mix', 'source', 'difficulty', 'length'].every((k) => string(setup[k])) &&
    strings(setup.topics) &&
    optional(setup.format, (v) => v === 'coffee-chat' || v === 'resume-story') &&
    optional(setup.from, string) &&
    optional(setup.list, (v) => {
      const l = record(v)
      return string(l.name) && strings(l.numbers)
    }) &&
    optional(x.setupTurns, (v) => list(v, setupTurn)) &&
    optional(x.current, (v) => {
      const c = record(v)
      return (
        string(c.number) &&
        string(c.asked) &&
        typeof c.followUp === 'boolean' &&
        optional(c.at, number)
      )
    }) &&
    // The interview page reads the last round.
    Array.isArray(x.rounds) &&
    x.rounds.length > 0 &&
    list(x.rounds, (v) => {
      const r = record(v)
      return (
        list(r.turns, message) &&
        list(r.answers, (v) => {
          const a = record(v)
          return (
            string(a.number) &&
            string(a.asked) &&
            number(a.score) &&
            a.score >= 0 &&
            a.score <= 10 &&
            string(a.takeaway) &&
            optional(a.delivery, (d) => d === 'pass' || d === 'fail')
          )
        })
      )
    }) &&
    optional(x.summary, (v) => {
      const s = record(v)
      return string(s.overall) && strings(s.strengths) && strings(s.improve)
    })
  )
}
const placement = (raw: unknown): raw is Placement => {
  const x = record(raw)
  return (
    string(x.role) &&
    strings(x.items) &&
    number(x.startedAt) &&
    optional(x.finishedAt, number) &&
    number(x.byRules) &&
    Number.isInteger(x.byRules) &&
    x.byRules >= 0
  )
}
const day = (x: unknown): x is string =>
  string(x) && /^\d{4}-\d{2}-\d{2}$/.test(x) && Number.isFinite(Date.parse(`${x}T00:00`))
const studyPlan = (raw: unknown): raw is StudyPlan => {
  const x = record(raw)
  return (
    string(x.role) &&
    day(x.interviewDate) &&
    number(x.weeklyGoal) &&
    day(x.start) &&
    number(x.createdAt) &&
    (x.by === 'ai' || x.by === 'rules') &&
    string(x.summary) &&
    Array.isArray(x.weeks) &&
    x.weeks.length > 0 &&
    list(x.weeks, (v) => {
      const w = record(v)
      return (
        string(w.focus) &&
        strings(w.sessions) &&
        strings(w.questions) &&
        // Plans saved before mocks were scheduled have none.
        optional(w.mocks, (m) => list(m, (k) => (PLAN_MOCKS as readonly unknown[]).includes(k)))
      )
    })
  )
}
const withMocks = (p: StudyPlan): StudyPlan => ({
  ...p,
  weeks: p.weeks.map((w) => ({ ...w, mocks: w.mocks ?? [] })),
})

const badge = (raw: unknown): raw is { at: number } => number(record(raw).at)
const gameResult = (raw: unknown): raw is GameResult => {
  const x = record(raw)
  return (
    number(x.at) &&
    typeof x.solved === 'boolean' &&
    number(x.mistakes) &&
    Number.isInteger(x.mistakes) &&
    x.mistakes >= 0
  )
}
// Badge ids are slugs and game keys "<game>:<YYYY-MM-DD>"; other keys are dropped on read.
const badgeId = (key: string) => /^[a-z0-9-]{1,80}$/.test(key)
const gameKey = (key: string) => /^[a-z][a-z-]{0,30}:[\d-]{10}$/.test(key) && day(key.slice(-10))
const keyed = <T>(x: unknown, valid: (key: string) => boolean, ok: (x: unknown) => x is T) =>
  Object.fromEntries(Object.entries(entries(x, ok)).filter(([key]) => valid(key)))

// Questions merged into another (data/merged.json): their saved work moves to the question kept.
// It runs on every read, so a store, a backup or another tab still on the old ids all catch up,
// and once moved nothing is left to move.
// Own keys only: saved data may hold any string, such as "constructor".
const keptId = (id: string) => (Object.hasOwn(merged.ids, id) ? merged.ids[id as never] : undefined)
const keptNumber = (n: string) =>
  Object.hasOwn(merged.numbers, n) ? merged.numbers[n as never] : undefined
const unique = (ids: string[], kept: (id: string) => string | undefined) => [
  ...new Set(ids.map((id) => kept(id) ?? id)),
]
function moveMerged(p: Progress): Progress {
  const planned = new Set<string>()
  const moved = (o: object) => Object.keys(o).some(keptId)
  if (
    ![p.drills, p.starred, p.tags, p.focus, p.notes].some(moved) &&
    !p.log.some((e) => keptId(e.id)) &&
    !Object.values(p.sets).some((s) => s.items.some(keptId)) &&
    !p.placement?.items.some(keptId) &&
    !p.plan?.weeks.some((w) => w.questions.some(keptNumber))
  )
    return p
  const drills = { ...p.drills },
    starred = { ...p.starred },
    tags = { ...p.tags },
    focus = { ...p.focus },
    notes = { ...p.notes }
  for (const [id, d] of Object.entries(p.drills)) {
    const to = keptId(id)
    if (!to) continue
    delete drills[id]
    const kept = drills[to]
    const attempts = [
      ...(kept?.attempts ?? []),
      ...(d.attempts ?? []).map((a) => ({ ...a, from: a.from ?? id })),
    ]
      .sort((a, b) => a.at - b.at)
      .filter((a, i, all) => i === 0 || all[i - 1].at !== a.at)
      .slice(-KEEP_ATTEMPTS)
    const latest = kept && kept.at >= d.at ? kept : d
    // The newer record's wordings go last: the next drill avoids the last one asked.
    const older = latest === d ? kept : d
    const newer = latest.asked ?? []
    const asked = [...(older?.asked ?? []).filter((w) => !newer.includes(w)), ...newer]
    drills[to] = { verdict: latest.verdict, at: latest.at, asked, attempts }
  }
  for (const [id, to] of Object.entries(merged.ids)) {
    if (p.starred[id]) starred[to] = true
    if (p.tags[id]) tags[to] ??= p.tags[id]
    if (p.focus[id]) focus[to] = Math.max(focus[to] ?? 0, p.focus[id])
    const note = p.notes[id]
    if (note) notes[to] = notes[to] ? `${notes[to]}\n\n${note}` : note
    for (const field of [starred, tags, focus, notes]) delete field[id]
  }
  return {
    ...p,
    drills,
    starred,
    tags,
    focus,
    notes,
    sets: Object.fromEntries(
      Object.entries(p.sets).map(([id, set]) => [id, { ...set, items: unique(set.items, keptId) }]),
    ),
    log: p.log.map((e) => ({ ...e, id: keptId(e.id) ?? e.id })),
    ...(p.placement
      ? { placement: { ...p.placement, items: unique(p.placement.items, keptId) } }
      : {}),
    ...(p.plan
      ? {
          plan: {
            ...p.plan,
            // A question once, in the first week that had it or a question merged into it.
            weeks: p.plan.weeks.map((w) => ({
              ...w,
              questions: unique(w.questions, keptNumber).filter(
                (n) => !planned.has(n) && planned.add(n),
              ),
            })),
          },
        }
      : {}),
  }
}

// A versioned store still exposes the same learner-state shape to callers and backups.
function read(saved: Record<string, unknown>): Progress {
  return moveMerged(readRaw(saved))
}
function readRaw(saved: Record<string, unknown>): Progress {
  return {
    starred: entries(saved.starred, (x): x is true => x === true),
    tags: entries(saved.tags, (x): x is Tag => x === 'mastered' || x === 'weak'),
    drills: entries(saved.drills, drill),
    focus: entries(saved.focus, number),
    sessions: Object.fromEntries(
      Object.entries(record(saved.sessions)).map(([id, x]) => [id, entries(x, session)]),
    ),
    conversations: entries(saved.conversations, conversation),
    mocks: entries(saved.mocks, mock),
    ...(placement(saved.placement) ? { placement: saved.placement } : {}),
    ...(studyPlan(saved.plan) ? { plan: withMocks(saved.plan) } : {}),
    notes: readNotes(saved.notes),
    mine: readMine(saved.mine),
    sets: readSets(saved.sets),
    log: readLog(saved.log),
    badges: keyed(saved.badges, badgeId, badge),
    games: keyed(saved.games, gameKey, gameResult),
    ...activityOf(saved.activity),
  }
}
// Each day's counts, keeping only well-formed days; none at all leaves the field out.
function activityOf(x: unknown): Pick<Progress, 'activity'> {
  const activity = keyed(x, day, (raw): raw is { answered: number; concepts: number } => {
    const d = record(raw)
    return revision(d.answered) && revision(d.concepts)
  })
  const days = Object.entries(activity).map(([key, d]) => [
    key,
    { answered: d.answered, concepts: d.concepts },
  ])
  return days.length ? { activity: Object.fromEntries(days) } : {}
}

type Sync = { revision: number; reset: number; deleted: Record<string, number> }
type Store = { progress: Progress; sync: Sync }
const freshSync = (): Sync => ({ revision: 0, reset: 0, deleted: {} })
const revision = (x: unknown): x is number => number(x) && Number.isSafeInteger(x) && x >= 0
let warned = false
function unavailable() {
  if (!warned) console.warn('Progress storage unavailable; changes remain in this tab.')
  warned = true
}
function load(): Store | undefined {
  if (typeof window === 'undefined') return { progress: EMPTY, sync: freshSync() }
  let raw: string | null = null
  try {
    raw = localStorage.getItem(KEY)
    if (!raw) return { progress: EMPTY, sync: freshSync() }
    const saved = record(JSON.parse(raw)),
      meta = record(saved._sync)
    return {
      progress: read(saved),
      sync: {
        revision: revision(meta.revision) ? meta.revision : 0,
        reset: revision(meta.reset) ? meta.reset : 0,
        deleted: entries(meta.deleted, revision),
      },
    }
  } catch {
    // Text that won't parse is set aside before the next write replaces it, as applications.ts does.
    // The first copy stays: a later bad read must not replace it.
    if (raw)
      try {
        if (localStorage.getItem(UNREADABLE) === null) localStorage.setItem(UNREADABLE, raw)
      } catch {
        // Nowhere to keep it.
      }
    unavailable()
    return undefined
  }
}
// The copy of saved progress that couldn't be read, until the student downloads or discards it.
const UNREADABLE = `${KEY}-unreadable`
export function unreadableCopy(): string | null {
  try {
    return localStorage.getItem(UNREADABLE)
  } catch {
    return null
  }
}
export function discardUnreadableCopy() {
  try {
    localStorage.removeItem(UNREADABLE)
  } catch {
    // Storage is blocked: there is no copy to remove.
  }
}
let committed = load() ?? { progress: EMPTY, sync: freshSync() }
// The latest state read from or written to disk (or the empty one, when nothing readable was
// there): what the next write builds on when nothing readable is on disk, and the revision new
// changes have seen.
let basis = committed
let progress = committed.progress
const listeners = new Set<() => void>()
type Change = {
  base: number
  afterReset?: { revision?: number }
  resetStamp?: { revision?: number }
  deleteStamps?: Map<string, { revision?: number }>
  apply: (p: Progress, sync: Sync, seen: number) => Progress
  reset?: boolean
  // Kept only once written (a new own question takes its id from what's on disk then); a failed
  // write over a readable disk drops it instead of keeping it to replay.
  mustSave?: boolean
  dropped?: boolean
}
const pending: Change[] = []
// Changes committed here whose write failed, oldest first. A later commit or another tab's save
// replays them on the disk's new state, so a write that works saves them too without losing
// another tab's. Invariant, kept by commit and storageChanged: while the disk's revision is still
// basis's, `committed` is this list replayed on `basis`, so a commit then needn't replay it.
const unsaved: Change[] = []
let failed = false
let lastReset: { revision?: number } | undefined
const deletedEntities = new Map<string, { revision?: number }>()
const entityFields = ['mine', 'conversations', 'mocks', 'sets'] as const
const recordFields = [
  'starred',
  'tags',
  'drills',
  'focus',
  'conversations',
  'mocks',
  'notes',
  'mine',
  'sets',
  'badges',
  'games',
] as const
const localDeletions = new Map<string, { revision?: number }>()
const deletedSince = (sync: Sync, path: string, seen: number, observed: typeof localDeletions) =>
  (sync.deleted[path] ?? 0) > Math.max(seen, observed.get(path)?.revision ?? 0)
const notify = () => listeners.forEach((l) => l())
const seenBy = (change: Change) => Math.max(change.base, change.afterReset?.revision ?? 0)
function apply(change: Change, store: Store): Store {
  const sync = {
    ...store.sync,
    deleted: { ...store.sync.deleted },
    revision: store.sync.revision + 1,
  }
  const seen = seenBy(change)
  if (!change.reset && sync.reset > seen) return { ...store, sync }
  if (change.reset) {
    sync.reset = sync.revision
    sync.deleted = {}
  }
  return { progress: change.apply(store.progress, sync, seen), sync }
}
// Applies a change for a write, stamping the revisions its reset and deletions got. A replay after
// a failed write stamps them again, so the changes after it still count as having seen them.
function stamped(store: Store, change: Change): Store {
  const next = apply(change, store)
  if (change.resetStamp) change.resetStamp.revision = next.sync.revision
  for (const [path, stamp] of change.deleteStamps ?? [])
    if (next.sync.deleted[path] === next.sync.revision) stamp.revision = next.sync.revision
  return next
}
// Reader memoization (including own-question identity and weak lessons) depends on unchanged
// branches retaining their references across optimistic updates and storage-event reloads.
function share(next: Progress): Progress {
  let same = true
  const out = { ...next }
  const keep = <K extends keyof Progress>(key: K) => {
    if (JSON.stringify(progress[key]) === JSON.stringify(next[key])) {
      if (key in next) out[key] = progress[key]
    } else same = false
  }
  for (const key of [
    'starred',
    'tags',
    'drills',
    'focus',
    'sessions',
    'conversations',
    'mocks',
    'placement',
    'plan',
    'notes',
    'mine',
    'sets',
    'log',
    'badges',
    'games',
    'activity',
  ] as const)
    keep(key)
  return same ? progress : out
}
function publish() {
  progress = share(pending.reduce((p, change) => apply(change, p), committed).progress)
  notify()
}
function transact(change: Change, optimistic = true): Promise<void> {
  pending.push(change)
  if (change.reset) {
    lastReset = {}
    change.resetStamp = lastReset
  }
  if (optimistic) {
    progress = share(apply(change, { progress, sync: committed.sync }).progress)
    notify()
  }
  const commit = () => {
    // The lock covers read, conflict resolution, ID allocation and the single durable write.
    const disk = load()
    const moved = !!disk && disk.sync.revision !== basis.sync.revision
    if (disk) basis = disk
    const before = moved ? unsaved.reduce(stamped, basis) : unsaved.length ? committed : basis
    committed = stamped(before, change)
    try {
      localStorage.setItem(
        KEY,
        JSON.stringify({ ...committed.progress, v: 2, _sync: committed.sync }),
      )
      unsaved.length = 0
      basis = committed
      failed = false
    } catch {
      // Kept to replay on the disk's next state. A new own question is dropped unless nothing on
      // disk is readable (storage blocked for every tab): then it is kept like the rest.
      if (disk && change.mustSave) {
        committed = before
        change.dropped = true
      } else unsaved.push(change)
      failed = true
      unavailable()
    }
    pending.splice(pending.indexOf(change), 1)
    publish()
  }
  if (!navigator.locks) {
    commit()
    return Promise.resolve()
  }
  // A disabled lock API writes unlocked, as without one.
  return navigator.locks.request(KEY, commit).catch(() => {
    if (pending.includes(change)) commit()
  })
}
const changed = (a: unknown, b: unknown) => JSON.stringify(a) !== JSON.stringify(b)
function update(next: Progress, reset = false, deletedMine?: string) {
  const before = progress
  // Capture only preceding local deletes. Their commit stamps authorize a later local replacement
  // without making unrelated stale remote work newer than a deletion it never observed.
  const observed = new Map(localDeletions)
  const deleteStamps = new Map<string, { revision?: number }>()
  if (!reset) {
    for (const field of recordFields) {
      const removed = new Set(Object.keys(before[field]).filter((id) => !(id in next[field])))
      if (field === 'mine' && deletedMine) removed.add(deletedMine)
      for (const id of removed) {
        const stamp = {},
          path = `${field}:${id}`
        localDeletions.set(path, stamp)
        deleteStamps.set(path, stamp)
        if (entityFields.some((entity) => entity === field)) deletedEntities.set(id, stamp)
      }
    }
  }
  const change: Change = {
    deleteStamps,
    base: basis.sync.revision,
    afterReset: lastReset,
    reset,
    apply: (latest, sync, seen) => {
      if (reset) return next
      const out: Record<string, unknown> = { ...latest }
      const accepted = new Set<string>()
      const blocked = (path: string) => deletedSince(sync, path, seen, observed)
      for (const field of recordFields) {
        let values: Record<string, unknown> = { ...latest[field] }
        const old = record(before[field]),
          wanted = record(next[field])
        for (const id of new Set([...Object.keys(old), ...Object.keys(wanted)])) {
          if (!changed(old[id], wanted[id])) continue
          const path = `${field}:${id}`
          if (wanted[id] === undefined) {
            const { [id]: _removed, ...rest } = values
            values = rest
            sync.deleted[path] = sync.revision
            accepted.add(path)
            continue
          }
          if (blocked(path) || (field !== 'mine' && blocked(`mine:${id}`))) continue
          // A badge or a day's game result is set once: another tab's earlier one stays.
          if ((field === 'badges' || field === 'games') && values[id] !== undefined) continue
          accepted.add(path)
          let value = wanted[id]
          if (field === 'drills' && drill(value) && drill(values[id])) {
            const previous = drill(old[id]) ? old[id] : undefined,
              current = values[id]
            const additions = (value.attempts ?? []).filter(
              (a) => !(previous?.attempts ?? []).includes(a),
            )
            const wording = additions.at(-1)?.wording
            const asked = [...new Set([...(current.asked ?? []), ...(value.asked ?? [])])]
            value = {
              ...value,
              asked: wording ? [...asked.filter((w) => w !== wording), wording] : asked,
              attempts: [...(current.attempts ?? []), ...additions].slice(-KEEP_ATTEMPTS),
            }
          }
          if (field === 'sets') {
            const desired = record(value),
              previous = record(old[id]),
              current = record(values[id])
            if (strings(desired.items) && strings(previous.items) && strings(current.items)) {
              const desiredItems = desired.items,
                previousItems = previous.items
              const removed = new Set(previousItems.filter((i) => !desiredItems.includes(i)))
              value = {
                ...desired,
                items: [
                  ...new Set([
                    ...current.items.filter((i) => !removed.has(i)),
                    ...desiredItems.filter((i) => !previousItems.includes(i)),
                  ]),
                ],
              }
            }
            const set = record(value)
            if (strings(set.items))
              value = {
                ...set,
                items: set.items.filter((id) => !blocked(`mine:${id}`)),
              }
          }
          values = { ...values, [id]: value }
        }
        out[field] = values
      }
      const sessions = { ...latest.sessions }
      for (const [lesson, concepts] of Object.entries(next.sessions)) {
        const marks = { ...sessions[lesson] }
        for (const [id, mark] of Object.entries(concepts))
          if (changed(before.sessions[lesson]?.[id], mark)) marks[id] = mark
        sessions[lesson] = marks
      }
      out.sessions = sessions
      for (const field of ['placement', 'plan'] as const)
        if (changed(before[field], next[field])) out[field] = next[field]
      if (
        before.placement &&
        next.placement &&
        latest.placement &&
        before.placement.startedAt === next.placement.startedAt &&
        latest.placement.startedAt === next.placement.startedAt
      ) {
        const was = before.placement,
          wanted = next.placement,
          current = latest.placement
        out.placement = {
          ...current,
          ...Object.fromEntries(
            Object.entries(wanted).filter(([key, value]) => changed(record(was)[key], value)),
          ),
          byRules: current.byRules + wanted.byRules - was.byRules,
        }
      }
      const added = next.log.filter((e) => {
        if (before.log.includes(e)) return false
        if (e.type === 'mine-delete' || e.type === 'set-delete') return true
        if (blocked(`mine:${e.id}`) || (e.set && blocked(`sets:${e.set}`))) return false
        const field =
          e.type === 'note'
            ? 'notes'
            : e.type === 'star' || e.type === 'unstar'
              ? 'starred'
              : e.type === 'mastered' || e.type === 'weak' || e.type === 'untag'
                ? 'tags'
                : undefined
        const path = `${field}:${e.id}`
        return !field || !blocked(path) || accepted.has(path)
      })
      out.log = [...latest.log, ...added].slice(-KEEP_LOG)
      // Practice counts add up: this tab's new practice goes on top of another tab's.
      const activity = { ...latest.activity }
      for (const [key, d] of Object.entries(next.activity ?? {})) {
        const was = before.activity?.[key],
          have = activity[key]
        const answered = d.answered - (was?.answered ?? 0),
          concepts = d.concepts - (was?.concepts ?? 0)
        if (answered || concepts)
          activity[key] = {
            answered: Math.max(0, (have?.answered ?? 0) + answered),
            concepts: Math.max(0, (have?.concepts ?? 0) + concepts),
          }
      }
      out.activity = activity
      if (deletedMine) {
        sync.deleted[`mine:${deletedMine}`] = sync.revision
        for (const field of ['mine', 'notes', 'starred', 'tags', 'drills', 'focus']) {
          const { [deletedMine]: _removed, ...rest } = record(out[field])
          out[field] = rest
        }
        const sets = readSets(out.sets)
        out.sets = Object.fromEntries(
          Object.entries(sets).map(([id, set]) => [
            id,
            { ...set, items: set.items.filter((id) => id !== deletedMine) },
          ]),
        )
        out.log = readLog(out.log).filter((e) => e.id !== deletedMine || e.type === 'mine-delete')
      }
      return read(out)
    },
  }
  void transact(change)
}

// Another tab saved: show its state, with this tab's unsaved changes replayed on it.
function storageChanged(event: StorageEvent) {
  if (event.key !== KEY && event.key !== null) return
  const disk = load()
  if (!disk || disk.sync.revision < basis.sync.revision) return
  basis = disk
  committed = unsaved.reduce(stamped, disk)
  publish()
}
if (typeof window !== 'undefined') {
  window.addEventListener('storage', storageChanged)
  if (import.meta.hot)
    import.meta.hot.dispose(() => window.removeEventListener('storage', storageChanged))
}

const subscribe = (listener: () => void) => {
  listeners.add(listener)
  return () => listeners.delete(listener)
}

// A local calendar day as YYYY-MM-DD (data/activity counts practice by it).
export const dayKey = (t: number) => {
  const d = new Date(t)
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}
// The day counts with one more answer or concept today.
function practiced(kind: 'answered' | 'concepts') {
  const key = dayKey(Date.now())
  const today = progress.activity?.[key] ?? { answered: 0, concepts: 0 }
  return { activity: { ...progress.activity, [key]: { ...today, [kind]: today[kind] + 1 } } }
}

// The log with one more action.
const logged = (type: Activity['type'], id: string, set?: string) => ({
  log: [...progress.log, { at: Date.now(), type, id, ...(set ? { set } : {}) }].slice(-KEEP_LOG),
})

export function toggleStar(id: string) {
  const { [id]: was, ...rest } = progress.starred
  trackQuestion('mark', id, { detail: 'starred', value: was ? 0 : 1 })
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
  // Switching Weak to Mastered (or back) clears the one it had.
  if (was && !cleared) trackQuestion('mark', id, { detail: was, value: 0 })
  trackQuestion('mark', id, { detail: tag, value: cleared ? 0 : 1 })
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
  trackQuestion('reveal', id)
  update({ ...progress, ...logged('reveal', id) })
}

export function recordSessionConcept(lessonId: string, concept: string, status: SessionStatus) {
  track({ name: 'concept', target: lessonId, detail: status, label: concept })
  const was = progress.sessions[lessonId] ?? {}
  // A repeated update for a concept already counted today doesn't count again.
  const counted = was[concept] && dayKey(was[concept].at) === dayKey(Date.now())
  update({
    ...progress,
    sessions: {
      ...progress.sessions,
      [lessonId]: { ...was, [concept]: { status, at: Date.now() } },
    },
    ...(counted ? {} : practiced('concepts')),
  })
}

export function recordDrill(
  id: string,
  result: {
    verdict: Verdict
    points?: PointResult[]
    helped?: boolean
    hinted?: boolean
    takeaway?: string
    delivery?: Delivery
  },
  wording?: string,
) {
  const was = progress.drills[id]
  if (result.points?.length) {
    const score = outOf10(result.points, result.helped, result.delivery, result.hinted)
    trackQuestion('drill', id, {
      detail: bandLabel(score),
      value: score,
      points: result.points.map((p) => p[0]).join(''),
    })
  }
  const before = was?.asked ?? []
  const asked = wording ? [...before.filter((w) => w !== wording), wording] : before
  const at = Date.now()
  const attempt: Attempt = {
    at,
    verdict: result.verdict,
    points: result.points ?? [],
    ...(result.helped ? { helped: true } : {}),
    ...(result.hinted ? { hinted: true } : {}),
    ...(result.takeaway ? { takeaway: result.takeaway } : {}),
    ...(result.delivery ? { delivery: result.delivery } : {}),
    ...(wording ? { wording } : {}),
  }
  const attempts = [...(was?.attempts ?? []), attempt].slice(-KEEP_ATTEMPTS)
  update({
    ...progress,
    drills: { ...progress.drills, [id]: { verdict: result.verdict, at, asked, attempts } },
    ...(attempt.points.length ? practiced('answered') : {}),
  })
}

export const drillHistory = (id: string) => progress.drills[id]

// From the latest saved test, so answers scored late (AI replies arrive after the next question)
// don't overwrite each other.
export const savePlacement = (next: (current: Placement | undefined) => Placement) =>
  update({ ...progress, placement: next(progress.placement) })
export const savePlan = (plan: StudyPlan) => update({ ...progress, plan })

// Adds newly earned badges (data/badges), each stamped now; earned ones keep their first time.
export function awardBadges(ids: string[]) {
  const at = Date.now()
  const fresh = ids.filter((id) => badgeId(id) && !progress.badges[id])
  if (!fresh.length) return
  update({
    ...progress,
    badges: { ...progress.badges, ...Object.fromEntries(fresh.map((id) => [id, { at }])) },
  })
}

// A daily game finished (data/games), keyed "<game>:<YYYY-MM-DD>". The day's first result stays.
export function recordGame(game: string, dayKey: string, result: Omit<GameResult, 'at'>) {
  const key = `${game}:${dayKey}`
  const saved = keyed({ [key]: { ...result, at: Date.now() } }, gameKey, gameResult)[key]
  if (!saved || progress.games[key]) return
  update({ ...progress, games: { ...progress.games, [key]: saved } })
}

// Clears everything (tests, the reviewers' demo menu, and Reset on Progress).
export const resetProgress = () => update(EMPTY, true)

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
  // A file with no progress in it would restore as a reset.
  if (file.kind !== BACKUP || file.version !== 1 || record(file.progress) !== file.progress)
    throw new Error('This file isn’t a backup from Wall Street Prep Interview Prep.')
  return { progress: read(record(file.progress)), savedAt: text(file.savedAt, 40) || undefined }
}
export const restoreBackup = (json: string) => update(readBackup(json).progress, true)

export const noteOf = (id: string): string | undefined => progress.notes[id]

// A private note on a question; an empty one is removed.
export function setNote(id: string, note: string) {
  const { [id]: _was, ...rest } = progress.notes
  // The limit is for typing: a longer saved note (merged questions' notes, joined) isn't cut.
  const kept = note.slice(0, Math.max(LIMITS.note, progress.notes[id]?.length ?? 0))
  update({
    ...progress,
    notes: kept.trim() ? { ...rest, [id]: kept } : rest,
    ...logged('note', id),
  })
}

// Adds or edits one of the student's own questions; a new one takes the next number.
export function saveMine(
  draft: Omit<MyQuestion, 'id' | 'number' | 'at'> & { id?: string },
): Promise<MyQuestion> {
  const at = Date.now()
  const checkId = draft.id ?? 'my-1'
  const checked = readMine({ [checkId]: { ...draft, id: checkId, at } })[checkId]
  if (!checked) throw new Error('A question needs its wording and a difficulty.')
  let saved = checked
  const observed = new Map(localDeletions)
  const change: Change = {
    base: basis.sync.revision,
    afterReset: lastReset,
    apply: (latest, sync, seen) => {
      const next = Math.max(0, ...Object.keys(latest.mine).map((id) => Number(id.slice(3)))) + 1
      const id = draft.id ?? `my-${next}`
      saved = { ...checked, id, number: `MY-${id.slice(3)}`, at: latest.mine[id]?.at ?? at }
      if (draft.id && deletedSince(sync, `mine:${id}`, seen, observed)) return latest
      return { ...latest, mine: { ...latest.mine, [id]: saved } }
    },
    // A new one's id must not move once given: it exists once it's written.
    ...(draft.id ? {} : { mustSave: true }),
  }
  return transact(change, false).then(() => {
    if (change.dropped)
      throw new Error(
        'This question couldn’t be saved: this browser’s storage is full. Download a backup, free some space and try again.',
      )
    return saved
  })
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
  update(
    {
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
    },
    false,
    id,
  )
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
// Saves a session the AI built (data/builtSchema), all in one write: its questions as own questions
// marked as the AI's, and the set that is the session. Nothing is kept if the write fails.
export function saveBuilt(
  topic: string,
  built: Extract<BuiltReply, { scope: 'finance' }>,
): Promise<StudySet> {
  const { id } = newConversation()
  const at = Date.now()
  let saved: StudySet | undefined
  const change: Change = {
    base: basis.sync.revision,
    afterReset: lastReset,
    apply: (latest) => {
      const first = Math.max(0, ...Object.keys(latest.mine).map((k) => Number(k.slice(3)))) + 1
      const mine = readMine(
        Object.fromEntries(
          built.concepts.map((c, i) => [
            `my-${first + i}`,
            { ...c.question, id: `my-${first + i}`, by: 'ai', at },
          ]),
        ),
      )
      saved = readSets({
        [id]: {
          id,
          name: built.title,
          items: Object.keys(mine),
          at,
          by: 'ai',
          session: {
            topic,
            intro: built.intro,
            concepts: built.concepts.map((c, i) => ({
              id: `own-c${i + 1}`,
              title: c.title,
              goal: c.goal,
            })),
          },
        },
      })[id]
      if (!saved) return latest
      return { ...latest, mine: { ...latest.mine, ...mine }, sets: { ...latest.sets, [id]: saved } }
    },
    mustSave: true,
  }
  return transact(change, false).then(() => {
    if (change.dropped || !saved)
      throw new Error(
        'This session couldn’t be saved: this browser’s storage is full. Download a backup, free some space and try again.',
      )
    return saved
  })
}
// Deletes a built session: the set, its conversations, and the questions the AI wrote for it.
export function deleteBuilt(id: string) {
  const set = progress.sets[id]
  if (!set?.session) return
  const { [id]: _gone, ...sets } = progress.sets
  update({
    ...progress,
    sets,
    conversations: Object.fromEntries(
      Object.entries(progress.conversations).filter(([, c]) => c.lessonId !== id),
    ),
    ...logged('set-delete', id),
  })
  for (const item of set.items) if (progress.mine[item]?.by === 'ai') deleteMine(item)
}
// Sets, newest first.
export const setsByDate = (p: Progress) => Object.values(p.sets).sort((a, b) => b.at - a.at)

// Replaces everything at once (demo progress for reviewers; see data/demo).
export const replaceProgress = (next: Progress) => update(next, true)

// Saves a study conversation (new or continued), stamped with when. Reopening one without
// changing it isn't activity, so it keeps its time.
export function saveConversation(c: Omit<Conversation, 'updatedAt'>) {
  const was = progress.conversations[c.id]
  const content = (x: Omit<Conversation, 'updatedAt'>) =>
    JSON.stringify([x.messages, x.current, x.covered])
  if (was && content(was) === content(c)) return
  if (!was) track({ name: 'session', target: c.lessonId, detail: 'start' })
  if (c.current === 'done' && was?.current !== 'done')
    track({ name: 'session', target: c.lessonId, detail: 'finish' })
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

// Saves a mock interview as it goes, stamped with when.
export function saveMock(m: Omit<MockInterview, 'updatedAt'>) {
  const was = progress.mocks[m.id]
  if (!was) track({ name: 'mock', detail: 'start' })
  if (m.done && !was?.done) {
    const scores = m.rounds.flatMap((r) => r.answers.map((a) => a.score))
    const average = scores.length ? scores.reduce((a, b) => a + b, 0) / scores.length : 0
    track({ name: 'mock', detail: 'finish', value: Math.round(average * 10) })
  }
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
const FORMAT_NAME: Record<string, string> = {
  'coffee-chat': 'Coffee chat',
  'resume-story': 'Resume story',
}
const LENGTH_NAME: Record<string, string> = {
  quick: 'Quick round',
  interview: 'Standard length',
  superday: 'Superday',
}
// A saved setup may hold an unknown value: it reads as the default.
const named = (names: Record<string, string>, key: string, fallback: string) =>
  Object.hasOwn(names, key) ? names[key] : names[fallback]
export function mockTitle(m: MockInterview) {
  const mix = named(MIX_NAME, m.setup.mix, 'full')
  if (m.setup.format) return FORMAT_NAME[m.setup.format]
  if (m.setup.list) return m.setup.list.name
  if (m.setup.length === 'superday') return `Superday · ${mix}`
  return `${m.setup.topics.length ? m.setup.topics.join(', ') : mix} · ${named(LENGTH_NAME, m.setup.length, 'interview')}`
}

// A new conversation's id and start time.
export const newConversation = () => ({
  id: `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 7)}`,
  startedAt: Date.now(),
})

// Capture before asynchronous work, then check before publishing its results. A reset or entity
// deletion invalidates old work, including changes from another tab not yet delivered as events.
// Fresh work after a local reset remains valid once that reset's queued commit receives its revision.
export function progressWriteGuard(id?: string): () => boolean {
  const reset = lastReset,
    deletion = id ? deletedEntities.get(id) : undefined,
    base = basis.sync.revision
  return () => {
    if (lastReset !== reset || (id && deletedEntities.get(id) !== deletion)) return false
    // While writes fail, this tab's state is the disk's with its unsaved changes replayed on it.
    const sync = (failed ? committed : (load() ?? committed)).sync
    const seen = Math.max(base, reset?.revision ?? 0)
    return (
      sync.reset <= seen &&
      (!id ||
        entityFields.every(
          (field) =>
            (sync.deleted[`${field}:${id}`] ?? 0) <= Math.max(seen, deletion?.revision ?? 0),
        ))
    )
  }
}

export const currentProgress = () => progress
export const useProgress = () => useSyncExternalStore(subscribe, currentProgress)
// Whether the latest write failed (storage full or blocked), until one works again.
export const saveFailed = () => failed
export const useSaveFailed = () => useSyncExternalStore(subscribe, saveFailed)

// The latest drill's score out of 10, when there is one.
export function lastScore(record?: DrillRecord) {
  const last = record?.attempts?.at(-1)
  return last?.points.length
    ? outOf10(last.points, last.helped, last.delivery, last.hinted)
    : undefined
}

// Which score band a question falls in, for the Question Bank's Score filter.
export function scoreBandOf(record?: DrillRecord): ScoreBand {
  return bandOf(lastScore(record))
}
