import { useSyncExternalStore } from 'react'
import { ROLES, type Role } from '@/data/curriculum'

// The role the student is preparing for, and how deep (see data/relevance), remembered across the
// app: Questions, the plan and Progress follow both. Investment Banking, Focused by default.
export type Depth = 'focused' | 'comprehensive'
export const DEPTHS: { id: Depth; label: string; detail: string }[] = [
  { id: 'focused', label: 'Focused', detail: 'Always- and usually-asked questions for your role.' },
  {
    id: 'comprehensive',
    label: 'Comprehensive',
    detail: 'Adds the questions that sometimes come up.',
  },
]

const KEY = 'role'
const DEPTH_KEY = 'depth'
const listeners = new Set<() => void>()

function load<T extends string>(key: string, allowed: readonly T[]): T {
  try {
    const saved = localStorage.getItem(key)
    return allowed.includes(saved as T) ? (saved as T) : allowed[0]
  } catch {
    return allowed[0]
  }
}
function save(key: string, value: string) {
  try {
    localStorage.setItem(key, value)
  } catch {
    // Storage can be blocked; the choice still applies for this visit.
  }
  listeners.forEach((l) => l())
}
let role = load(KEY, ROLES)
let depth = load(
  DEPTH_KEY,
  DEPTHS.map((d) => d.id),
)

export function setRole(next: Role) {
  role = next
  save(KEY, next)
}
export function setDepth(next: Depth) {
  depth = next
  save(DEPTH_KEY, next)
}

// Whether the student has picked a role, rather than having the default.
export function roleChosen() {
  try {
    return localStorage.getItem(KEY) !== null
  } catch {
    return true
  }
}

const subscribe = (l: () => void) => {
  listeners.add(l)
  return () => {
    listeners.delete(l)
  }
}
export const currentRole = () => role
export const currentDepth = () => depth
export const useRole = () => useSyncExternalStore(subscribe, currentRole)
export const useDepth = () => useSyncExternalStore(subscribe, currentDepth)
