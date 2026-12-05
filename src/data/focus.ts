import { CHAPTERS, type Chapter } from './curriculum'
import type { PointResult } from './drill'
import type { Attempt, DrillRecord } from './progress'
import {
  QUESTION_INFO,
  questionById,
  TOPIC_QUESTIONS,
  type QuestionEntry as Question,
} from './questionIndex'
import { syllabusFor } from './syllabus'

// Focus Areas: what to work on, worked out from drill results.
//
// A question's scored key points are each tagged with the concept they test (./concepts, one file
// per topic). Missing the same concept across questions means the concept is weak: learn it in
// the study session that teaches it, then test it with a few of its questions. A question that
// went badly without a weak concept behind it just needs practice: drill it again.

export type Concept = { id: string; title: string; lessons: string[]; topic: Chapter }
import files from 'virtual:wsp-data/concepts'
import tagged from 'virtual:wsp-data/tags'

// Files are named by topic, e.g. accounting.json for Accounting.
const TOPIC_FILE: Record<string, Chapter> = {
  accounting: 'Accounting',
  ev: 'EV / Equity Value / Capital Structure',
  valuation: 'Valuation',
  ma: 'M&A',
  lbo: 'LBO / Sponsors',
  modeling: 'Financial Modeling / Excel Logic',
  markets: 'Corporate Finance / Markets',
  brainteasers: 'Brainteasers',
  industry: 'Industry / Deal Judgment',
  behavioral: 'Behavioral / Practical Judgment',
}

export const CONCEPTS: Record<string, Concept> = {}
for (const [path, file] of Object.entries(files)) {
  const topic = TOPIC_FILE[path.replace(/^.*\/|\.json$/g, '')]
  if (!topic) continue
  // Sessions that actually teach a concept (it's in their syllabus) come first, so "Learn it"
  // opens the session built for it rather than one that only touches on it.
  const teaches = (lesson: string, id: string) => !!file.syllabus?.[lesson]?.includes(id)
  for (const c of file.concepts) {
    const taught = Object.keys(file.syllabus ?? {}).filter((l) => teaches(l, c.id))
    const lessons = [...new Set([...taught, ...c.lessons])]
    CONCEPTS[c.id] = { ...c, lessons, topic }
  }
}

// The concept each scored key point tests (in order). Every question is tagged, by its concepts'
// places among every concept, file by file.
const IDS = Object.values(files).flatMap((file) => file.concepts.map((c) => c.id))
const TAGS = new Map(
  Object.entries(QUESTION_INFO).flatMap(([section, questions]) =>
    questions.map((x, i) => [x.number, tagged[section][i].map((at) => IDS[at])] as const),
  ),
)
export const conceptsOf = (x: Question) => TAGS.get(x.number) ?? []

const ALL = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
// Every question that tests a concept, in the topic's usual order.
// Indexed on first use: the student model asks for every concept, and a scan of every question
// per concept took ~100 ms.
let byConcept: Map<string, Question[]> | undefined
export const questionsFor = (conceptId: string) => {
  if (!byConcept) {
    byConcept = new Map()
    for (const x of ALL)
      for (const id of new Set(conceptsOf(x))) {
        const list = byConcept.get(id)
        if (list) list.push(x)
        else byConcept.set(id, [x])
      }
  }
  return byConcept.get(conceptId) ?? []
}

// How a concept went in one attempt: needing to be taught counts as missing everything.
const resultFor = (x: Question, a: Attempt, conceptId: string): PointResult | null => {
  const i = conceptsOf(x).indexOf(conceptId)
  // An attempt moved from a merged question scored that question's key points.
  if (i < 0 || a.from) return null
  return a.helped ? 'missed' : (a.points[i] ?? null)
}

export type Evidence = { question: Question; at: number; result: PointResult; helped: boolean }

// A concept is weak when it fell short in two or more different questions (one miss is just that
// answer, a question to practice), or when they needed it taught. Two hits in a row clear it, which
// a concept drill of a few questions gives; misses before that point no longer count.
// Study sessions add to that: a concept left shaky in a session's quick check (since it was last
// cleared) is weak too, and one understood in a session after the misses is "learned": ready to
// be tested, which only a drill can confirm.
// Understood is yes or no, by the latest evidence: understood once its point was hit in a drill or
// it was understood in a study session, and no longer once it's missed, needed teaching or left
// shaky after that. A single question is enough: points are graded per concept.
function conceptState(
  conceptId: string,
  drills: Record<string, DrillRecord>,
  study?: { status: 'understood' | 'shaky'; at: number },
) {
  const evidence: Evidence[] = questionsFor(conceptId)
    .flatMap((x) =>
      (drills[x.id]?.attempts ?? []).flatMap((a) => {
        const result = resultFor(x, a, conceptId)
        return result ? [{ question: x, at: a.at, result, helped: !!a.helped }] : []
      }),
    )
    .sort((a, b) => a.at - b.at)
  let since = 0
  evidence.forEach((e, i) => {
    if (i > 0 && e.result === 'hit' && evidence[i - 1].result === 'hit') since = i + 1
  })
  const clearedAt = since > 0 ? evidence[since - 1].at : 0
  const open = evidence.slice(since).filter((e) => e.result !== 'hit')
  const missedIn = [...new Set(open.map((e) => e.question))]
  const shaky = !!study && study.status === 'shaky' && study.at > clearedAt
  const weak = missedIn.length >= 2 || open.some((e) => e.helped) || shaky
  const lastMiss = open.at(-1)?.at ?? 0
  const learned = !!study && study.status === 'understood' && study.at > lastMiss
  const drilledIn = new Set(evidence.map((e) => e.question)).size
  const last = evidence.at(-1)
  const understood =
    study && (!last || study.at > last.at) ? study.status === 'understood' : last?.result === 'hit'
  return { missedIn, weak, shaky, learned, drilledIn, understood }
}

// What the student's drills say about each of a study session's concepts, for its opening: not
// drilled yet, solid (drilled, nothing missed since it last cleared), or needing work (with the
// questions it slipped in, each with its drill's one-line takeaway when there is one).
export type ConceptRecord = {
  concept: string
  standing: 'not-drilled' | 'solid' | 'needs-work'
  drilledIn: number
  missedIn: { number: string; takeaway?: string }[]
}
export function conceptRecords(
  ids: string[],
  drills: Record<string, DrillRecord>,
): ConceptRecord[] {
  return ids.map((id) => {
    const { missedIn, drilledIn } = conceptState(id, drills)
    return {
      concept: id,
      standing: !drilledIn ? 'not-drilled' : missedIn.length ? 'needs-work' : 'solid',
      drilledIn,
      missedIn: [...missedIn].reverse().map((x) => ({
        number: x.number,
        takeaway: drills[x.id]?.attempts?.at(-1)?.takeaway,
      })),
    }
  })
}

export type WeakConcept = {
  concept: Concept
  // Left shaky in a study session; understood in one since the misses (time to test it).
  shaky: boolean
  learned: boolean
  // Distinct questions where it fell short, most recent first.
  missedIn: Question[]
  // The concept's questions, for practice: the ones it was missed in first.
  questions: Question[]
}
export type PracticeQuestion = {
  question: Question
  source: 'drill' | 'you'
  at: number
  verdict?: DrillRecord['verdict']
  // Why it's here: what its latest drill missed, in a sentence (empty when there's no drill).
  why: string
  // Where to learn what it missed: the session for the first concept that fell short, opened on it.
  learn: { lesson: string; concept: string } | null
}

// The concepts with something behind them: a drill of one of their questions, or a study
// session's mark. Only these can be weak or understood, so the rest of the ~1,000 are never looked
// at: each would scan its questions for attempts and find none, four times as Home opens.
function practiced(
  drills: Record<string, DrillRecord>,
  study: Record<string, { status: 'understood' | 'shaky'; at: number }>,
) {
  const ids = new Set(Object.keys(study))
  for (const [id, record] of Object.entries(drills)) {
    const x = record.attempts?.length ? questionById(id) : undefined
    if (x) for (const concept of conceptsOf(x)) ids.add(concept)
  }
  return ids
}

// The latest study-session result for each concept, across sessions.
function latestStudy(
  sessions: Record<string, Record<string, { status: 'understood' | 'shaky'; at: number }>>,
) {
  const latest: Record<string, { status: 'understood' | 'shaky'; at: number }> = {}
  for (const concepts of Object.values(sessions))
    for (const [id, r] of Object.entries(concepts))
      if (!latest[id] || r.at > latest[id].at) latest[id] = r
  return latest
}

// How many of a topic's concepts (its study sessions' syllabi) the student understands, for
// Progress's topic rows (see conceptState). Either kind of practice moves it.
export function conceptsUnderstood(
  // One study session or several (a whole topic): concepts taught in more than one count once
  lessonId: string | readonly string[],
  drills: Record<string, DrillRecord>,
  sessions: Record<string, Record<string, { status: 'understood' | 'shaky'; at: number }>>,
) {
  const study = latestStudy(sessions)
  const ids = [
    ...new Set(
      (typeof lessonId === 'string' ? [lessonId] : lessonId).flatMap((l) =>
        syllabusFor(l).map((i) => i.id),
      ),
    ),
  ]
  const some = practiced(drills, study)
  const understood = ids.filter(
    (id) => some.has(id) && conceptState(id, drills, study[id]).understood,
  ).length
  return { understood, total: ids.length }
}

// The concepts an attempt fell short on (all of them when it had to be taught).
const missedIn = (x: Question, a: Attempt) =>
  a.from ? [] : conceptsOf(x).filter((_, i) => a.helped || a.points[i] !== 'hit')

// Why a question needs practice, in words (the coach's one-line takeaway when the AI scored it),
// and the one place to learn what it missed.
function diagnosis(x: Question, a: Attempt) {
  const scoredPoints = a.points.length
  const hits = a.points.filter((p) => p === 'hit').length
  // Just what was missed: drills scored before takeaways were short may carry the fix after a colon.
  const why =
    a.takeaway?.split(/[:;]/)[0].replace(/[.,]?\s*$/, '.') ||
    (a.helped
      ? 'You needed this one taught before you could answer it.'
      : `You covered ${hits} of ${scoredPoints} key points.`)
  const concept = missedIn(x, a)
    .map((id) => CONCEPTS[id])
    .find((c) => c?.lessons.length)
  return { why, learn: concept ? { lesson: concept.lessons[0], concept: concept.id } : null }
}

type Sessions = Record<string, Record<string, { status: 'understood' | 'shaky'; at: number }>>
const NO_SESSIONS: Sessions = {}
// The weak concepts of the same drills and study results are worked out once (saved progress is
// replaced, never changed in place): as Home opens, its cards, every interview it suggests, the
// student model and the plan each ask, and each answer is a pass over every drill.
const weakOf = new WeakMap<object, WeakMap<Sessions, readonly WeakConcept[]>>()
function weakConcepts(drills: Record<string, DrillRecord>, sessions: Sessions) {
  let bySessions = weakOf.get(drills)
  if (!bySessions) weakOf.set(drills, (bySessions = new WeakMap()))
  const known = bySessions.get(sessions)
  if (known) return known
  const study = latestStudy(sessions)
  const some = practiced(drills, study)
  const concepts: WeakConcept[] = []
  for (const id of Object.keys(CONCEPTS)) {
    if (!some.has(id)) continue
    const { missedIn: found, weak, shaky, learned } = conceptState(id, drills, study[id])
    if (!weak) continue
    const missedIn = [...found].reverse()
    const rest = questionsFor(id).filter((x) => !missedIn.includes(x))
    concepts.push({
      concept: CONCEPTS[id],
      missedIn,
      questions: [...missedIn, ...rest],
      shaky,
      learned,
    })
  }
  concepts.sort((a, b) => b.missedIn.length - a.missedIn.length)
  bySessions.set(sessions, concepts)
  return concepts
}

export function focusAreas(
  drills: Record<string, DrillRecord>,
  focus: Record<string, number>,
  sessions: Sessions = NO_SESSIONS,
): { concepts: readonly WeakConcept[]; questions: PracticeQuestion[] } {
  const concepts = weakConcepts(drills, sessions)
  const weakIds = new Set(concepts.map((c) => c.concept.id))

  // A question to practice: its latest drill fell short, but not because of a weak concept (those
  // show under the concept); or the student added it and hasn't drilled it to a 9 or 10 since.
  const questions: PracticeQuestion[] = []
  for (const [id, record] of Object.entries(drills)) {
    const x = questionById(id)
    const last = record.attempts?.at(-1)
    if (!x || !last || last.verdict === 'ready' || focus[id]) continue
    const shortOn = missedIn(x, last)
    if (shortOn.some((c) => weakIds.has(c))) continue
    questions.push({
      question: x,
      source: 'drill',
      at: last.at,
      verdict: last.verdict,
      ...diagnosis(x, last),
    })
  }
  for (const [id, at] of Object.entries(focus)) {
    const x = questionById(id)
    if (!x) continue
    const record = drills[id]
    if (record && record.at > at && record.verdict === 'ready') continue
    const last = record?.attempts?.at(-1)
    questions.push({
      question: x,
      source: 'you',
      at,
      verdict: record?.verdict,
      ...(last && last.verdict !== 'ready' ? diagnosis(x, last) : { why: '', learn: null }),
    })
  }
  questions.sort((a, b) => b.at - a.at)
  return { concepts, questions }
}

// A short concept test: a few different questions that test it, the ones missed most recently
// first, so passing shows understanding rather than one memorized answer.
export const conceptDrillSet = (c: WeakConcept, size = 3) => c.questions.slice(0, size)
