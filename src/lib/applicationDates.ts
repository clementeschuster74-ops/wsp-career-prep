import { useSyncExternalStore } from 'react'
import { daysUntil } from './goals'

// The application dates the student tracks, remembered in this browser like their goals: a firm,
// whether its applications open or close, and the day. Home's Upcoming lists the ones still ahead,
// soonest first, under the interview. Its own key: 'applications' is the Applications tracker's.
export type Application = { id: string; firm: string; kind: 'opens' | 'closes'; date: string }
export const MAX_FIRM = 60

const KEY = 'application-dates'
const DAY = /^\d{4}-\d{2}-\d{2}$/
const listeners = new Set<() => void>()

const valid = (x: Partial<Application> | null): x is Application =>
  typeof x?.id === 'string' &&
  typeof x.firm === 'string' &&
  x.firm.trim() !== '' &&
  (x.kind === 'opens' || x.kind === 'closes') &&
  typeof x.date === 'string' &&
  DAY.test(x.date)

function load(): Application[] {
  try {
    const saved = JSON.parse(localStorage.getItem(KEY) ?? '[]') as unknown
    return Array.isArray(saved)
      ? saved.filter(valid).map((x) => ({ ...x, firm: x.firm.trim().slice(0, MAX_FIRM) }))
      : []
  } catch {
    return []
  }
}
let applications = load()

function set(next: Application[]) {
  applications = next
  try {
    localStorage.setItem(KEY, JSON.stringify(next))
  } catch {
    // Storage can be blocked; the dates still show for this visit.
  }
  listeners.forEach((l) => l())
}

// Adds a date, or replaces the one with its id; dates already passed are dropped as it saves.
export function saveApplication(x: Omit<Application, 'id'> & { id?: string }) {
  const id = x.id ?? `${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}`
  const kept = applications.filter((a) => a.id !== id && daysUntil(a.date) >= 0)
  set([...kept, { ...x, id, firm: x.firm.trim().slice(0, MAX_FIRM) }])
}

export const removeApplication = (id: string) => set(applications.filter((a) => a.id !== id))

const current = () => applications
export const useApplications = () =>
  useSyncExternalStore((l) => {
    listeners.add(l)
    return () => listeners.delete(l)
  }, current)

// The dates still ahead (today counts), soonest first.
export const ahead = (xs: Application[]) =>
  xs.filter((x) => daysUntil(x.date) >= 0).sort((a, b) => a.date.localeCompare(b.date))
