import { useMemo } from 'react'
import {
  blankApplication,
  currentApplications,
  FIELD_LIMITS,
  PROGRAMS,
  saveApplication as saveEntry,
  useApplications as useEntries,
  type Application as Entry,
} from '@/data/applications'
import { daysUntil } from './goals'

// Home's Upcoming shows the opening and closing dates the student keeps in the Applications
// tracker: one row per date, id `<entry id>:<opens|closes>`. Adding a date on Home adds the firm to
// the tracker; deleting one clears that date and leaves the rest of the entry.
export type Application = { id: string; firm: string; kind: 'opens' | 'closes'; date: string }
export const MAX_FIRM = FIELD_LIMITS.firm

const rowsOf = (entries: Entry[]): Application[] =>
  entries.flatMap((e) =>
    (['opens', 'closes'] as const).flatMap((kind) =>
      e[kind] ? [{ id: `${e.id}:${kind}`, firm: e.firm, kind, date: e[kind] }] : [],
    ),
  )

const entryOf = (rowId: string) => {
  const [id, kind] = rowId.split(':') as [string, Application['kind']]
  const entry = currentApplications().find((e) => e.id === id)
  return entry && { entry, kind }
}

export function saveApplication(x: Omit<Application, 'id'> & { id?: string }) {
  const found = x.id ? entryOf(x.id) : undefined
  // A new date goes on the firm's entry in the first program when there is one, so the tracker
  // shows one row for it.
  const same = (e: Entry) =>
    e.program === PROGRAMS[0].id && e.firm.toLowerCase() === x.firm.trim().toLowerCase()
  const entry =
    found?.entry ??
    currentApplications().find(same) ??
    blankApplication(x.firm.trim(), PROGRAMS[0].id)
  saveEntry({
    ...entry,
    // Editing a date on Home can rename its firm; adding one keeps the tracker's spelling.
    firm: found ? x.firm.trim() : entry.firm,
    ...(found ? { [found.kind]: null } : {}),
    [x.kind]: x.date,
  })
}

export function removeApplication(rowId: string) {
  const found = entryOf(rowId)
  if (found) saveEntry({ ...found.entry, [found.kind]: null })
}

export function useApplications() {
  const entries = useEntries()
  return useMemo(() => rowsOf(entries), [entries])
}

// The dates still ahead (today counts), soonest first.
export const ahead = (xs: Application[]) =>
  xs.filter((x) => daysUntil(x.date) >= 0).sort((a, b) => a.date.localeCompare(b.date))

// Dates saved on Home before the tracker existed ('application-dates') move into it once.
try {
  const old = localStorage.getItem('application-dates')
  if (old) {
    const list = JSON.parse(old) as unknown
    if (Array.isArray(list))
      for (const a of list as Partial<Application>[])
        if (
          typeof a?.firm === 'string' &&
          a.firm.trim() &&
          (a.kind === 'opens' || a.kind === 'closes') &&
          typeof a.date === 'string'
        )
          saveApplication({ firm: a.firm, kind: a.kind, date: a.date })
    localStorage.removeItem('application-dates')
  }
} catch {
  // Unreadable or blocked storage: leave the old key where it is.
}
