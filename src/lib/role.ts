import { useSyncExternalStore } from 'react'
import { ROLES, type Role } from '@/data/curriculum'
import { syncAcrossTabs } from './storageSync'

// The role the student is preparing for, remembered across the app: Questions, the plan and
// Progress follow it (see data/relevance). Investment Banking by default.
const KEY = 'role'
const listeners = new Set<() => void>()

function load(): Role {
  try {
    const saved = localStorage.getItem(KEY)
    return ROLES.includes(saved as Role) ? (saved as Role) : ROLES[0]
  } catch {
    return ROLES[0]
  }
}
function save(value: string) {
  try {
    localStorage.setItem(KEY, value)
  } catch {
    // Storage can be blocked; the choice still applies for this visit.
  }
  listeners.forEach((l) => l())
}
let role = load()
// A role chosen in another tab applies here too.
syncAcrossTabs(KEY, () => (role = load()), listeners)
try {
  // The retired Focused / Comprehensive setting.
  localStorage.removeItem('depth')
} catch {
  // Storage can be blocked.
}

export function setRole(next: Role) {
  role = next
  save(next)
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
export const useRole = () => useSyncExternalStore(subscribe, currentRole)
