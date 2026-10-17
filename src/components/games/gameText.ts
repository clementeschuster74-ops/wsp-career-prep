import type { GameId } from '@/data/games'
import type { GameResult } from '@/data/progress'
import { questionsUrl, readQuestionView } from '@/lib/routes'

// What the daily games say: dates, and how a result reads.

const parts = (key: string) => {
  const [y, m, d] = key.split('-').map(Number)
  return new Date(y, m - 1, d)
}
export const weekday = (key: string) => ({
  day: parts(key).toLocaleDateString('en-US', { weekday: 'short' }),
  date: parts(key).toLocaleDateString('en-US', { month: 'short', day: 'numeric' }),
})
// "Wednesday, Oct 8", for a game's heading.
export const longDate = (key: string) =>
  parts(key).toLocaleDateString('en-US', { weekday: 'long', month: 'short', day: 'numeric' })
// "Oct 5 to 11", or across months "Sep 28 to Oct 4".
export function weekRange(week: string[]) {
  const a = weekday(week[0]).date
  const b = weekday(week[6]).date
  return a.split(' ')[0] === b.split(' ')[0] ? `${a} to ${b.split(' ')[1]}` : `${a} to ${b}`
}

const plural = (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`

// How a finished game reads, for its day's card and its end screen.
export function resultLine(game: GameId, r: Pick<GameResult, 'solved' | 'mistakes'>) {
  if (game === 'order-up')
    return r.solved
      ? 'All in order on the first try'
      : `${plural(r.mistakes, 'step', 'steps')} out of place`
  return r.solved
    ? r.mistakes === 0
      ? 'Solved, no mistakes'
      : `Solved, ${plural(r.mistakes, 'mistake', 'mistakes')}`
    : 'Not solved'
}
// A day's card, in one word, with the score band that colors its dot.
export function resultTag(game: GameId, r: Pick<GameResult, 'solved' | 'mistakes'>) {
  if (r.solved && r.mistakes === 0) return { text: 'Perfect', band: 'nailed' } as const
  if (game === 'order-up') return { text: 'Finished', band: 'almost' } as const
  return r.solved
    ? ({ text: 'Solved', band: 'almost' } as const)
    : ({ text: 'Missed', band: 'shaky' } as const)
}

export const drillUrl = (number: string) =>
  questionsUrl(readQuestionView(new URLSearchParams()), number, true)
