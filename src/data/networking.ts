import { useSyncExternalStore } from 'react'
import { firmKey } from './firms'

// The people the student keeps in Networking (the embedded Resume Builder's recruiting CRM,
// resume-builder/app/crm-state.mjs), read here so the Applications tracker can show who they've
// talked to at each firm. Same site, so the same browser storage; read only, never written from
// here. Networking checks the whole record when it saves; this side only picks out the fields it
// shows and skips anything it can't read.
const KEY = 'wsp-recruiting-crm:v1'

export type FirmContact = {
  name: string
  role: string
  // Networking's own status: To contact, Contacted, Replied, Meeting scheduled, Keep in touch.
  status: string
  // The last day they were in touch (YYYY-MM-DD), or '' when no activity is logged.
  last: string
}

const str = (x: unknown) => (typeof x === 'string' ? x.trim() : '')
const rows = (x: unknown) =>
  Array.isArray(x)
    ? x.filter((r): r is Record<string, unknown> => !!r && typeof r === 'object')
    : []

// Each firm's people (by firmKey), the most recently in touch first; archived ones left out.
export function contactsByFirm(saved: unknown): Map<string, FirmContact[]> {
  const data = (saved ?? {}) as Record<string, unknown>
  const firms = new Map(
    rows(data.firms)
      .filter((f) => f.archived !== true)
      .map((f) => [str(f.id), str(f.name)]),
  )
  const last = new Map<string, string>()
  for (const a of rows(data.activities)) {
    const id = str(a.contactId)
    const day = /^\d{4}-\d{2}-\d{2}$/.test(str(a.date)) ? str(a.date) : ''
    if (id && day > (last.get(id) ?? '')) last.set(id, day)
  }
  const out = new Map<string, FirmContact[]>()
  for (const c of rows(data.contacts)) {
    const firm = firms.get(str(c.firmId))
    const name = str(c.name)
    if (c.archived === true || !firm || !name) continue
    const key = firmKey(firm)
    out.set(key, [
      ...(out.get(key) ?? []),
      { name, role: str(c.role), status: str(c.status), last: last.get(str(c.id)) ?? '' },
    ])
  }
  for (const list of out.values()) list.sort((a, b) => b.last.localeCompare(a.last))
  return out
}

// Contacts with Networking's status still "To contact" haven't been talked to yet.
export const talkedTo = (c: FirmContact) => c.status !== 'To contact'

let raw: string | null = null
let byFirm = new Map<string, FirmContact[]>()
const listeners = new Set<() => void>()
function read() {
  let next: string | null = null
  try {
    next = localStorage.getItem(KEY)
  } catch {
    return
  }
  if (next === raw) return
  raw = next
  try {
    byFirm = contactsByFirm(next ? JSON.parse(next) : null)
  } catch {
    byFirm = new Map()
  }
}
if (typeof window !== 'undefined') {
  read()
  // Networking saves from its own frame, which reaches this page as a storage event.
  window.addEventListener('storage', (event) => {
    if (event.key !== KEY && event.key !== null) return
    read()
    listeners.forEach((l) => l())
  })
}

export const useFirmContacts = () =>
  useSyncExternalStore(
    (l) => {
      listeners.add(l)
      return () => listeners.delete(l)
    },
    () => byFirm,
    () => byFirm,
  )
