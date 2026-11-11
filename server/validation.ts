import type { DrillRequest } from './drill.js'
import type { InterviewRequest } from './interview.js'
import { checkLearner } from './learner.js'
import type { SessionRequest } from './session.js'

type Check = (value: unknown) => boolean
type Shape = Record<string, Check>
const string =
  (max = 16_000): Check =>
  (v) =>
    typeof v === 'string' && v.length <= max
const boolean: Check = (v) => typeof v === 'boolean'
const choices =
  (...values: unknown[]): Check =>
  (v) =>
    values.includes(v)
const number =
  (max: number): Check =>
  (v) =>
    typeof v === 'number' && Number.isFinite(v) && v >= 0 && v <= max
const nullable =
  (check: Check): Check =>
  (v) =>
    v === null || check(v)
const list =
  (max: number, check: Check): Check =>
  (v) =>
    Array.isArray(v) && v.length <= max && v.every(check)
const object =
  (required: Shape, options: Shape = {}): Check =>
  (v) => {
    if (!v || typeof v !== 'object' || Array.isArray(v)) return false
    const record = v as Record<string, unknown>
    const shape = { ...required, ...options }
    return (
      Object.entries(required).every(([key, check]) => key in record && check(record[key])) &&
      Object.entries(record).every(([key, value]) => Object.hasOwn(shape, key) && shape[key](value))
    )
  }
// A short app label (a role, a topic, a setup question): one line, so it can't pose as prompt text.
const label =
  (max = 60): Check =>
  (v) =>
    typeof v === 'string' && v.length <= max && !/[\p{Cc}\p{Zl}\p{Zp}]/u.test(v)
// Question text, capped near the real maxima: the bank's longest question is 310 characters, its
// longest answer 867, at most 5 key points (118) and 4 framework steps (154); a student's own
// question allows 500, 8000 and 5 points of 200 (LIMITS in src/data/progress.ts).
const Q_MAX = 1000
const A_MAX = 10_000
const points = (check: Check) => list(10, check)
const POINT_MAX = 400
// The student model every AI turn may carry (server/learner.ts).
const learner: Check = (v) => checkLearner(v) !== null
const history = list(1000, object({ from: choices('coach', 'student'), text: string() }))
const result = choices('hit', 'partial', 'missed')
const question = object(
  { q: string(Q_MAX), a: string(A_MAX), keyPoints: points(string(POINT_MAX)) },
  { note: string(16_000), framework: points(string(POINT_MAX)) },
)
const concept = object({ id: string(200), title: string(1000), goal: string(4000) })
const common = { question, history }
const drill = {
  attempt: object(
    {
      kind: choices('attempt'),
      ...common,
      attempt: choices(1, 2),
      final: boolean,
      helped: boolean,
      answer: string(),
    },
    { nudged: boolean, learner },
  ),
  explain: object({ kind: choices('explain'), ...common }, { learner }),
  chat: object(
    {
      kind: choices('chat'),
      ...common,
      text: string(),
      points: points(object({ point: string(POINT_MAX), result })),
    },
    { learner },
  ),
}
const recordOf =
  (max: number, check: Check): Check =>
  (v) =>
    !!v &&
    typeof v === 'object' &&
    !Array.isArray(v) &&
    Object.keys(v).length <= max &&
    Object.entries(v).every(([key, value]) => key.length <= 200 && check(value))
const session = object(
  {
    lesson: object({ title: string(1000), intro: string() }),
    syllabus: list(200, concept),
    status: recordOf(2000, choices('understood', 'shaky')),
    current: nullable(string(200)),
    focus: nullable(concept),
    history,
    text: string(),
  },
  {
    record: list(
      200,
      object({
        concept: string(200),
        standing: choices('not-drilled', 'solid', 'needs-work'),
        drilledIn: number(100_000),
        missedIn: list(2104, object({ number: string(100) }, { takeaway: string() })),
      }),
    ),
    fromDrill: nullable(
      object({ number: string(100), q: string(Q_MAX), score: number(10), takeaway: string() }),
    ),
    inline: boolean,
    attached: nullable(
      object({ number: string(100), q: string(Q_MAX), a: string(A_MAX), answerShown: boolean }),
    ),
    files: list(3, object({ name: string(120), content: string(12_288) })),
    onCurrent: number(1000),
    learner,
  },
)
const format = choices('coffee-chat', 'resume-story')
const interviewCommon = { ...common, role: label(), answer: string(), last: boolean }
const interview = {
  answer: object(
    { kind: choices('answer'), ...interviewCommon, followUps: boolean },
    { format, long: boolean, learner },
  ),
  followup: object({ kind: choices('followup'), ...interviewCommon }, { format }),
  summary: object(
    {
      kind: choices('summary'),
      role: label(),
      answers: list(
        2104,
        object(
          { q: string(Q_MAX), score: number(10), takeaway: string() },
          { delivery: choices('pass', 'fail') },
        ),
      ),
    },
    { format, learner },
  ),
  coordinator: object({
    kind: choices('coordinator'),
    message: string(),
    answering: nullable(label(200)),
    role: label(),
    setup: object(
      {},
      {
        mix: choices('full', 'technical', 'behavioral'),
        topics: list(12, label()),
        difficulty: choices('standard', 'advanced', 'adaptive'),
        length: choices('quick', 'interview', 'superday'),
        source: choices('all', 'needs-work', 'starred', 'not-tried'),
        count: number(2104),
        whole: boolean,
        format,
        from: string(200),
      },
    ),
    // The app's roles (6) and topics (10), which the prompt lists as the choices
    roles: list(12, label()),
    topics: list(12, label()),
    lists: object({
      'needs-work': number(100_000),
      starred: number(100_000),
      'not-tried': number(100_000),
    }),
    history,
  }),
}
function variant<T>(value: unknown, shapes: Record<string, Check>): T | null {
  const kind = (value as { kind?: unknown } | null)?.kind
  return typeof kind === 'string' && Object.hasOwn(shapes, kind) && shapes[kind](value)
    ? (value as T)
    : null
}
export const checkDrill = (value: unknown) => variant<DrillRequest>(value, drill)
export const checkSession = (value: unknown) => (session(value) ? (value as SessionRequest) : null)
export const checkInterview = (value: unknown) => variant<InterviewRequest>(value, interview)
