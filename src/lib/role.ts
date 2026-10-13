import { useSyncExternalStore } from 'react'
import { ROLES, type Role } from '@/data/curriculum'

// The role the student is preparing for, remembered across the app (the Report Card's dropdown
// sets it). Investment Banking by default.
const KEY = 'role'
const listeners = new Set<() => void>()

function load(): Role {
  try {
    const saved = localStorage.getItem(KEY)
    return (ROLES as readonly string[]).includes(saved ?? '') ? (saved as Role) : ROLES[0]
  } catch {
    return ROLES[0]
  }
}
let role = load()

export function setRole(next: Role) {
  role = next
  try {
    localStorage.setItem(KEY, next)
  } catch {
    // Storage can be blocked; the choice still applies for this visit.
  }
  listeners.forEach((l) => l())
}

// Whether the student has picked a role, rather than having the default.
export function roleChosen() {
  try {
    return localStorage.getItem(KEY) !== null
  } catch {
    return true
  }
}

export const currentRole = () => role
export const useRole = () =>
  useSyncExternalStore((l) => {
    listeners.add(l)
    return () => listeners.delete(l)
  }, currentRole)
