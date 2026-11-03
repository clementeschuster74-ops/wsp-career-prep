import { chaptersFor, type Chapter, type Role } from './curriculum'
import { isOwn, lastScore, type DrillRecord } from './progress'
import type { Question, SortId } from './questionMeta'
import { TIER_RANK, tierOf } from './relevance'

const numberOrder = new Intl.Collator(undefined, { numeric: true }).compare
const DIFFICULTY_RANK = { easy: 0, medium: 1, hard: 2 }

export function orderQuestions(
  xs: Question[],
  sort: SortId,
  role: Role,
  drills: Record<string, DrillRecord>,
  topicOf: (x: Question) => Chapter | undefined,
) {
  const byRole = chaptersFor(role)
  const [by, dir] = sort.split('-')
  const key = (x: Question): number | undefined =>
    by === 'asked'
      ? TIER_RANK[tierOf(role, x)]
      : by === 'difficulty'
        ? DIFFICULTY_RANK[x.difficulty]
        : by === 'score'
          ? lastScore(drills[x.id])
          : 0
  const up = by === 'asked' ? dir !== 'asc' : by === 'number' ? dir !== 'desc' : dir === 'asc'
  // Each question's topic rank once, not twice per comparison.
  const rank = new Map(xs.map((x) => [x, byRole.indexOf(topicOf(x)!)]))
  const byNumber = (a: Question, b: Question) =>
    (rank.get(a)! - rank.get(b)! ||
      Number(isOwn(a)) - Number(isOwn(b)) ||
      numberOrder(a.number, b.number)) * (by === 'number' && !up ? -1 : 1)
  const age = (x: Question) => drills[x.id]?.at ?? 0
  return [...xs].sort((a, b) => {
    if (sort === 'review') {
      const sa = lastScore(drills[a.id]),
        sb = lastScore(drills[b.id])
      if (sa !== sb) return sa === undefined ? 1 : sb === undefined ? -1 : sa - sb
      return age(a) - age(b) || byNumber(a, b)
    }
    const ka = key(a),
      kb = key(b)
    if (ka === kb) return byNumber(a, b)
    if (ka === undefined) return 1
    if (kb === undefined) return -1
    return up ? ka - kb : kb - ka
  })
}
