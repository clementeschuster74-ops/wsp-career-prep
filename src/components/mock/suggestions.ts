import { CHAPTER_SHORT, chaptersFor, type Chapter, type Role } from '@/data/curriculum'
import { PASS } from '@/data/behavioral'
import { bandOf } from '@/data/questionMeta'
import { BEHAVIORAL, DEFAULT_SETUP, MAX_COUNT, type MockSetup, type Source } from '@/data/mock'
import { catalogFor } from '@/data/mockCatalog'
import { lastScore, type DrillRecord } from '@/data/progress'
import { TOPIC_QUESTIONS } from '@/data/questionIndex'

// The interviews suggested on the Mock Interviews page, for the app's role: A good place to start
// (built from the student's own record) and the role's catalog (the headline set, then More
// interviews). Picking one opens the coordinator with the setup filled in.
export type Suggestion = {
  id: string
  title: string
  // How long it runs ("20 min").
  time: string
  detail: string
  // What the coordinator adds when confirming it (e.g. how many questions a list holds).
  note?: string
  setup: MockSetup
  group: 'for-you' | 'popular' | 'more'
}

// How long a setup runs, for a card.
export const timeOf = (s: MockSetup) =>
  s.count
    ? `${Math.max(5, Math.round((s.count * 2.5) / 5) * 5)} min`
    : { quick: '15 min', interview: '30–45 min', superday: '4 rounds' }[s.length]

const plural = (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`

// The technical topics the student has done worst on lately (Shaky on average), worst first.
function weakestTopics(role: Role, drills: Record<string, DrillRecord>): Chapter[] {
  return chaptersFor(role)
    .filter((c) => c !== BEHAVIORAL)
    .map((c) => {
      const scores = TOPIC_QUESTIONS[c]
        .map((x) => lastScore(drills[x.id]))
        .filter((n): n is number => n !== undefined)
      return { c, avg: scores.length ? scores.reduce((a, b) => a + b, 0) / scores.length : 10 }
    })
    .filter((t) => bandOf(t.avg) === 'shaky')
    .sort((a, b) => a.avg - b.avg)
    .slice(0, 2)
    .map((t) => t.c)
}

function forYou(
  role: Role,
  count: (s: Source) => number,
  drills: Record<string, DrillRecord>,
): Suggestion[] {
  const out: Suggestion[] = []
  const weak = count('needs-work')
  if (weak > 0) {
    // Never fewer than a mock needs to pass (PASS.min): a short list is topped up from the role's.
    const k = Math.max(PASS.min, Math.min(weak, 8))
    out.push({
      id: 'needs-work',
      title: 'Strengthen your weak areas',
      time: timeOf({ ...DEFAULT_SETUP, count: k }),
      detail: 'Built around your Shaky questions and the topics you’ve done worst on.',
      note: `You have ${plural(weak, 'Shaky question or one that tests a weak spot', 'Shaky questions or ones that test your weak spots')}. ${weak > k ? `I’ll pick ${k} of them.` : 'I’ll ask all of them.'}`,
      setup: { ...DEFAULT_SETUP, source: 'needs-work', count: k },
      group: 'for-you',
    })
  }
  const topics = weakestTopics(role, drills)
  if (topics.length) {
    const setup = { ...DEFAULT_SETUP, mix: 'technical' as const, topics, count: 6 }
    out.push({
      id: 'tune-up',
      title: `${topics.map((t) => CHAPTER_SHORT[t]).join(' & ')} tune-up`,
      time: timeOf(setup),
      detail: `Your recent answers in ${topics.length > 1 ? 'these topics' : 'this topic'} are Shaky.`,
      setup,
      group: 'for-you',
    })
  }
  const starred = count('starred')
  if (starred > 0) {
    const setup = {
      ...DEFAULT_SETUP,
      source: 'starred' as const,
      count: Math.max(PASS.min, Math.min(starred, MAX_COUNT)),
      whole: starred >= PASS.min,
    }
    out.push({
      id: 'starred',
      title: 'Your starred questions',
      time: timeOf(setup),
      detail: `${plural(starred, 'question', 'questions')} you’ve starred, asked like a real interview.`,
      note:
        starred > MAX_COUNT
          ? `You have ${starred} starred questions. I’ll take ${MAX_COUNT} of them.`
          : `You have ${plural(starred, 'starred question', 'starred questions')}. I’ll ask all of them.`,
      setup,
      group: 'for-you',
    })
  }
  // Nothing to work on yet: start with what matters most for the role, with enough questions for
  // the mock to count as passed (PASS.min).
  const untried = count('not-tried')
  if (!weak && !topics.length && untried >= PASS.min) {
    const k = Math.min(untried, 8)
    out.push({
      id: 'not-tried',
      title: 'Always-asked questions you haven’t tried',
      time: timeOf({ ...DEFAULT_SETUP, count: k }),
      detail: 'Always-asked questions on your list you haven’t drilled yet.',
      note: `You have ${plural(untried, 'always-asked question', 'always-asked questions')} on your list you haven’t drilled. ${untried > k ? `I’ll pick ${k} of them.` : 'I’ll ask all of them.'}`,
      setup: { ...DEFAULT_SETUP, mix: 'technical', source: 'not-tried', count: k },
      group: 'for-you',
    })
  }
  return out
}

export function suggestionsFor(
  role: Role,
  count: (s: Source) => number,
  drills: Record<string, DrillRecord>,
): Suggestion[] {
  const catalog = catalogFor(role).map((c) => ({
    id: c.id,
    title: c.title,
    time: c.time,
    detail: c.detail,
    setup: { ...DEFAULT_SETUP, ...c.setup },
    group: c.more ? ('more' as const) : ('popular' as const),
  }))
  // Each remembers the card it came from, for the card's last result
  return [...forYou(role, count, drills), ...catalog].map((x) => ({
    ...x,
    setup: { ...x.setup, from: x.id },
  }))
}
