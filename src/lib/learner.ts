import { useSyncExternalStore } from 'react'
import { syncAcrossTabs } from './storageSync'

// What the student asked to be called, remembered in this browser only: their name, or that they
// skipped the question (so the welcome screen asks just once). The welcome screen greets them
// with it.
export type Learner = { name: string; declined: boolean }

const KEY = 'learner'
const listeners = new Set<() => void>()

// The whole name as typed, trimmed, with repeated spaces collapsed.
export const cleanName = (name: string) => name.trim().replace(/\s+/g, ' ')

// Its characters as people see them (an emoji or an accented letter is one), so the 24-character
// limit never splits one.
export const NAME_MAX = 24
export const graphemes = (text: string) =>
  Array.from(new Intl.Segmenter().segment(text), (g) => g.segment)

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
// A name given in another tab applies here too.
syncAcrossTabs(KEY, () => (learner = load()), listeners)

export function setLearner(next: Learner) {
  learner = next
  try {
    localStorage.setItem(KEY, JSON.stringify(next))
  } catch {
    // Storage can be blocked; the name still applies for this visit.
  }
  listeners.forEach((l) => l())
}

export const currentLearner = () => learner
export const useLearner = () =>
  useSyncExternalStore((l) => {
    listeners.add(l)
    return () => listeners.delete(l)
  }, currentLearner)
