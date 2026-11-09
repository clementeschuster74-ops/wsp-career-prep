import { useSyncExternalStore } from 'react'
import { isDay } from '@/data/dayKey'
import { WEEKLY_GOALS } from '@/data/planSchema'
import { syncAcrossTabs } from './storageSync'

// The student's own targets, remembered in this browser: the date of their interview (or none),
// the bank it's with ('' when not given; the planner tailors to it), and how much they mean to
// practice each week (questions answered plus concepts studied).
export type Goals = { interviewDate: string | null; bank: string; weeklyGoal: number }
export const MAX_BANK = 60
export { WEEKLY_GOALS }

const KEY = 'goals'
const DEFAULT: Goals = { interviewDate: null, bank: '', weeklyGoal: 20 }
const listeners = new Set<() => void>()

function load(): Goals {
  try {
    const saved = JSON.parse(localStorage.getItem(KEY) ?? 'null') as Partial<Goals> | null
    return {
      interviewDate:
        typeof saved?.interviewDate === 'string' && isDay(saved.interviewDate)
          ? saved.interviewDate
          : null,
      bank: typeof saved?.bank === 'string' ? saved.bank.trim().slice(0, MAX_BANK) : '',
      weeklyGoal: (WEEKLY_GOALS as readonly number[]).includes(saved?.weeklyGoal ?? 0)
        ? saved!.weeklyGoal!
        : DEFAULT.weeklyGoal,
    }
  } catch {
    return DEFAULT
  }
}
let goals = load()
// Goals set in another tab apply here too.
syncAcrossTabs(KEY, () => (goals = load()), listeners)

export function setGoals(next: Goals) {
  goals = next
  try {
    localStorage.setItem(KEY, JSON.stringify(next))
  } catch {
    // Storage can be blocked; the goals still apply for this visit.
  }
  listeners.forEach((l) => l())
}

export const currentGoals = () => goals
export const useGoals = () =>
  useSyncExternalStore((l) => {
    listeners.add(l)
    return () => listeners.delete(l)
  }, currentGoals)

// Whole days from today until the interview: 0 on the day, negative once it's passed.
export function daysUntil(date: string, now = Date.now()) {
  const [y, m, d] = date.split('-').map(Number)
  const today = new Date(now)
  const start = new Date(today.getFullYear(), today.getMonth(), today.getDate())
  return Math.round((new Date(y, m - 1, d).getTime() - start.getTime()) / 86_400_000)
}

// The interview as one line: where, how soon and when (or that it has passed).
export function interviewLine(date: string, bank: string) {
  const days = daysUntil(date)
  const [y, m, d] = date.split('-').map(Number)
  const when = new Date(y, m - 1, d).toLocaleDateString('en-US', {
    weekday: 'short',
    month: 'short',
    day: 'numeric',
  })
  const at = bank ? ` at ${bank}` : ''
  if (days > 1) return `Interview${at} in ${days} days · ${when}`
  if (days === 1) return `Interview${at} tomorrow · ${when}`
  if (days === 0) return 'Interview today. Good luck.'
  return `Your interview on ${when} has passed. Update the date.`
}
