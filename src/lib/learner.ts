import { useSyncExternalStore } from 'react'

// What the student asked to be called, remembered in this browser only: their name, or that they
// skipped the question (so Progress asks just once). Progress greets them with it.
export type Learner = { name: string; declined: boolean }

const KEY = 'learner'
const listeners = new Set<() => void>()

// The whole name as typed, trimmed, with repeated spaces collapsed.
export const cleanName = (name: string) => name.trim().replace(/\s+/g, ' ')

function load(): Learner {
  try {
    const saved = JSON.parse(localStorage.getItem(KEY) ?? 'null') as Partial<Learner> | null
    return {
      name: typeof saved?.name === 'string' ? cleanName(saved.name) : '',
      declined: saved?.declined === true,
    }
  } catch {
    return { name: '', declined: false }
  }
}
let learner = load()

export function setLearner(next: Learner) {
  learner = next
  try {
    localStorage.setItem(KEY, JSON.stringify(next))
  } catch {
    // Storage can be blocked; the name still applies for this visit.
  }
  listeners.forEach((l) => l())
}

export const useLearner = () =>
  useSyncExternalStore(
    (l) => {
      listeners.add(l)
      return () => listeners.delete(l)
    },
    () => learner,
  )
