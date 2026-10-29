import { useMemo } from 'react'
import {
  blankApplication,
  currentApplications,
  FIELD_LIMITS,
  openStatus,
  PROGRAMS,
  saveApplication as saveEntry,
  useApplications as useEntries,
  type Application as Entry,
  type ProgramId,
  type Stage,
} from '@/data/applications'
import { listedFirm } from '@/data/firms'
import { postingsFor, useJobFeeds, type FeedPosting } from '@/data/jobFeeds'
import { daysUntil } from './goals'

// Home's Upcoming shows the banks the student follows in the Applications tracker (starred), and
// any other with a date still ahead. A date is one of the entry's opening and closing days, id
// `<entry id>:<opens|closes>`. Adding a date on Home adds the firm to the tracker; deleting one
// clears that date and leaves the rest of the entry.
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

// One bank on Home: the interview stage the tracker has it at, if any; its next date still ahead
// (today counts; with none of its own, the live posting's application deadline); else whether it is
// open now, by its own dates or a live posting's.
export type Bank = {
  id: string
  firm: string
  program: ProgramId
  interviewing: Stage | null
  next: Application | null
  open: boolean
}

// The tracker statuses that mean the student is interviewing there
const INTERVIEWING = new Set<Stage>(['phone', 'video', 'interview', 'superday'])
const collator = new Intl.Collator('en', { sensitivity: 'base' })
// What matters first: interviews, then banks opening, then banks closing, then the rest
const rank = (b: Bank) => (b.interviewing ? 0 : b.next?.kind === 'opens' ? 1 : b.next ? 2 : 3)

// The banks the tracker has at an interview stage, the starred ones and the others with a date
// ahead: interviews, openings, closings, each soonest first; then those with no date (starred) by
// name.
export function banksOf(entries: Entry[], postings: readonly FeedPosting[]): Bank[] {
  return entries
    .flatMap((e): Bank[] => {
      const interviewing = INTERVIEWING.has(e.stage) ? e.stage : null
      const listed = listedFirm(e.firm)
      const posting = (listed && postingsFor(postings, listed.name, e.program)[0]) || null
      const deadline = posting && !posting.closed ? posting.closes : null
      const next =
        rowsOf([e]).find((r) => daysUntil(r.date) >= 0) ??
        (!e.closes && deadline && daysUntil(deadline) >= 0
          ? { id: `${e.id}:closes`, firm: e.firm, kind: 'closes' as const, date: deadline }
          : null)
      if (!interviewing && !next && !e.starred) return []
      const opens = e.opens || posting?.opened || null
      const open = !next && openStatus({ opens, closes: e.closes ?? deadline }) === 'open'
      return [{ id: e.id, firm: e.firm, program: e.program, interviewing, next, open }]
    })
    .sort(
      (a, b) =>
        rank(a) - rank(b) ||
        (a.next?.date ?? '9999').localeCompare(b.next?.date ?? '9999') ||
        collator.compare(a.firm, b.firm),
    )
}

export function useBanks() {
  const entries = useEntries()
  const { postings } = useJobFeeds()
  return useMemo(() => banksOf(entries, postings), [entries, postings])
}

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
