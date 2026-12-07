// Sessions the student built from a topic ("Build your own session", docs/ai-session-builder.md).
// One is an AI study set carrying its teaching plan (StudySet.session in data/progress): the set's
// name is the title, its items the AI's questions. It opens at /sessions/<set id> like a
// curriculum session, and is taught by the same tutor.
import { checkBuilt, type BuiltReply } from './builtSchema'
import type { Chapter, Lesson, Section } from './curriculum'
import { keywords } from './matching'
import { currentProgress, type BuiltSession, type Progress, type StudySet } from './progress'
import { findLesson } from './sessions'
import { ownerFetch } from '@/lib/ownerFetch'
import { withLearner } from '@/lib/withLearner'

export type Built = StudySet & { session: BuiltSession }
export const MAX_BUILT = 30

// Built sessions, newest first.
export const builtSessions = (p: Progress): Built[] =>
  Object.values(p.sets)
    .filter((s): s is Built => !!s.session)
    .sort((a, b) => b.at - a.at)

export const builtLesson = (b: Built): Lesson => ({
  id: b.id,
  title: b.name,
  intro: b.session.intro,
  icon: 'Lightbulb',
  status: 'not-started',
})

// A session by id: the curriculum's, or one the student built (no topic or section of its own).
export function findSession(
  id: string,
  p: Progress = currentProgress(),
): { lesson: Lesson; chapter?: Chapter; section?: Section; built?: Built } | null {
  const built = p.sets[id]
  return built?.session
    ? { lesson: builtLesson(built as Built), built: built as Built }
    : findLesson(id)
}

// A session already built for this topic: the same words, in any order.
export function builtFor(topic: string, p: Progress = currentProgress()): Built | undefined {
  const words = keywords(topic).sort().join(' ')
  return words
    ? builtSessions(p).find((b) => keywords(b.session.topic).sort().join(' ') === words)
    : undefined
}

export class BuildError extends Error {}
const UNAVAILABLE =
  'The AI couldn’t build this session right now, so nothing was saved. Try again in a moment.'

// Asks the AI for a session on the topic. Only the topic, the role and the student model are sent.
// Throws a BuildError saying what happened, in words for the student, when there's no session.
export async function buildSession(
  topic: string,
  role: string,
  signal: AbortSignal,
): Promise<Extract<BuiltReply, { scope: 'finance' }>> {
  let res: Response
  try {
    res = await ownerFetch('/api/session', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(await withLearner({ kind: 'build', topic, role })),
      // The server gives the AI a minute, and one retry inside it.
      signal: AbortSignal.any([AbortSignal.timeout(75_000), signal]),
    })
  } catch (e) {
    if (signal.aborted) throw e
    throw new BuildError(UNAVAILABLE)
  }
  if (res.status === 429) {
    const minutes = Math.ceil(Number(res.headers.get('Retry-After')) / 60)
    throw new BuildError(
      `You’ve built several sessions. Try again ${minutes > 0 && minutes <= 60 ? `in ${minutes} minute${minutes === 1 ? '' : 's'}` : 'later'}.`,
    )
  }
  const built = res.ok ? checkBuilt(await res.json().catch(() => null)) : null
  if (!built) throw new BuildError(UNAVAILABLE)
  if (built.scope === 'off_topic')
    throw new BuildError(
      'Sessions cover finance interview topics. Try something like “sale-leaseback accounting” or “why private equity”.',
    )
  return built
}
