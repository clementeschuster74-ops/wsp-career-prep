import { lastScore, type DrillRecord } from '@/data/progress'
import { questionByNumber } from '@/data/questionIndex'
import { bandOf, type ScoreBand } from '@/data/questionMeta'
import { questionsUrl, type QuestionView } from '@/lib/routes'

// A sealed drill's run: its set as it was when it started, so answering a question (which can move
// it out of Redo Shaky, say) never reshuffles the set under the student. Kept per browser tab,
// under the drill's address without the question: `run:/questions?set=core:accounting&from=/progress`.
export type Run = { numbers: string[]; before: Record<string, ScoreBand>; at: number }

export const runKey = (view: QuestionView) => `run:${questionsUrl({ ...view, page: 1 })}`

export function getRun(key: string): Run | null {
  try {
    const run = JSON.parse(sessionStorage.getItem(key) ?? 'null')
    return Array.isArray(run?.numbers) ? run : null
  } catch {
    return null
  }
}

const band = (record?: DrillRecord) => bandOf(lastScore(record))

// Freezes `numbers` (and the band each is at now), and remembers it. Storage can be blocked; the
// drill still works for this visit, it just can't be picked up again after a reload.
export function startRun(
  key: string,
  xs: { id: string; number: string }[],
  drills: Record<string, DrillRecord>,
): Run {
  const run: Run = {
    numbers: xs.map((x) => x.number),
    before: Object.fromEntries(xs.map((x) => [x.number, band(drills[x.id])])),
    at: Date.now(),
  }
  try {
    sessionStorage.setItem(key, JSON.stringify(run))
  } catch {
    // Not remembered.
  }
  return run
}

export function clearRun(key: string) {
  try {
    sessionStorage.removeItem(key)
  } catch {
    // Nothing to clear.
  }
}

// A question page's run: the one this drill is in if it holds the question (and the drill isn't
// being started afresh, drill=1), otherwise a new one from the set as it is now.
export function runFor(
  key: string,
  set: { id: string; number: string }[],
  drills: Record<string, DrillRecord>,
  number: string,
  fresh: boolean,
) {
  const saved = fresh ? null : getRun(key)
  return saved?.numbers.includes(number) ? saved : startRun(key, set, drills)
}

const RANK: Record<ScoreBand, number> = { none: -1, shaky: 0, almost: 1, nailed: 2 }

// The Finish summary: how many of the run's questions were drilled since it started, how many came
// up a band, and how many now sit at Nailed It.
export function runSummary(run: Run, drills: Record<string, DrillRecord>) {
  const xs = run.numbers.map(questionByNumber).filter((x) => !!x)
  const now = (id: string) => band(drills[id])
  return {
    total: xs.length,
    drilled: xs.filter((x) => (drills[x.id]?.at ?? 0) >= run.at).length,
    up: xs.filter((x) => RANK[now(x.id)] > RANK[run.before[x.number] ?? 'none']).length,
    nailed: xs.filter((x) => now(x.id) === 'nailed').length,
  }
}
