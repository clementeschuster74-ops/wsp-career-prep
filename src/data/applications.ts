import { useSyncExternalStore } from 'react'
import { dayKey } from './activity'
import { firmKey } from './firms'

// The student's applications (the Applications page): each firm and program they're applying to,
// where it stands, the dates and details they've found, the posting and their notes. Kept in this
// browser like the rest of their progress, under its own key; checked item by item on every read,
// so one damaged entry never costs the others. Nothing here comes from a listings feed: every date,
// location and stage is one the student wrote down, and stays empty until they do.

// The recruiting programs, one tab each on the Applications page.
export const PROGRAMS = [
  { id: 'sa-2027', label: 'Summer Analyst 2027' },
  { id: 'ft-2027', label: 'Full-Time Programs 2027' },
  { id: 'sa-2028', label: 'Summer Analyst 2028' },
  { id: 'ft-2028', label: 'Full-Time Programs 2028' },
  { id: 'insight', label: 'Insight Programs' },
] as const
export type ProgramId = (typeof PROGRAMS)[number]['id']

// Where an application stands, in the order a bank's process runs, then the two ways it ends early
// and Not Applied (every firm's default) last. Saved ids keep their meaning across renames: a
// Superday is the Assessment Centre, an interview the face-to-face one, applied is Application
// Submitted.
export const STAGES = [
  { id: 'interested', label: 'Interested' },
  { id: 'applied', label: 'Application Submitted' },
  { id: 'online-test', label: 'Online Assessment' },
  { id: 'case-study', label: 'Case Study' },
  { id: 'hirevue', label: 'HireVue' },
  { id: 'phone', label: 'Telephone Interview' },
  { id: 'video', label: 'Video Interview' },
  { id: 'interview', label: 'Face-to-face Interview' },
  { id: 'superday', label: 'Assessment Centre' },
  { id: 'offer', label: 'Offer Received' },
  { id: 'rejected', label: 'Rejected' },
  { id: 'not-interested', label: 'Not Interested' },
  { id: 'not-applied', label: 'Not Applied' },
] as const
export type Stage = (typeof STAGES)[number]['id']

export const COVER_LETTER = [
  { id: 'required', label: 'Required' },
  { id: 'not-required', label: 'Not required' },
] as const
export type CoverLetter = (typeof COVER_LETTER)[number]['id'] | ''

export type Application = {
  id: string
  firm: string
  program: ProgramId
  // The program's name at the firm, e.g. "Investment Banking Summer Analyst" ('' when not given).
  role: string
  stage: Stage
  // YYYY-MM-DD, or null: when applications open and close, when they opened last year, and the day
  // the student applied.
  opens: string | null
  closes: string | null
  lastYear: string | null
  applied: string | null
  // How far the firm's process has got, in the student's words ("First-round interviews").
  latest: string
  // Where the program is, as typed: "New York, London".
  locations: string
  coverLetter: CoverLetter
  // The posting, an http(s) address ('' when not given).
  link: string
  notes: string
  // A bank the student follows: its dates show on Home. Kept only when on.
  starred?: boolean
  // When it last changed (ms).
  updated: number
}
export type ApplicationDraft = Omit<Application, 'id' | 'updated'> & { id?: string }

// A firm's entry with nothing written yet.
export const blankApplication = (firm: string, program: ProgramId): ApplicationDraft => ({
  firm,
  program,
  role: '',
  stage: 'not-applied',
  opens: null,
  closes: null,
  lastYear: null,
  applied: null,
  latest: '',
  locations: '',
  coverLetter: '',
  link: '',
  notes: '',
})

export const FIELD_LIMITS = {
  firm: 80,
  role: 120,
  latest: 80,
  locations: 120,
  link: 500,
  notes: 2000,
  count: 500,
}
const KEY = 'applications'

const str = (x: unknown, max: number) => (typeof x === 'string' ? x.trim().slice(0, max) : '')

// A real calendar day as YYYY-MM-DD, or null.
export function dateOrNull(x: unknown): string | null {
  if (typeof x !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(x)) return null
  const [y, m, d] = x.split('-').map(Number)
  const day = new Date(Date.UTC(y, m - 1, d))
  return day.getUTCFullYear() === y && day.getUTCMonth() === m - 1 && day.getUTCDate() === d
    ? x
    : null
}

// A posting's address as the student typed it, made openable: "https://" is added when there's no
// scheme. '' for nothing typed, null for anything that isn't an http(s) address (javascript:,
// mailto:, spaces...).
export function cleanLink(x: unknown): string | null {
  const text = typeof x === 'string' ? x.trim() : ''
  if (!text) return ''
  if (text.length > FIELD_LIMITS.link || /\s/.test(text)) return null
  try {
    const url = new URL(/^[a-z][a-z\d+.-]*:/i.test(text) ? text : `https://${text}`)
    return (url.protocol === 'https:' || url.protocol === 'http:') && url.hostname.includes('.')
      ? url.href
      : null
  } catch {
    return null
  }
}

// One saved entry, or null when it can't be one (no id or no firm). Anything else that's wrong is
// dropped back to empty, so the rest of the entry stays. A first-version entry has no program (it
// goes under the first tab) and may have a "next date", kept in its notes.
function readItem(x: unknown): Application | null {
  if (!x || typeof x !== 'object') return null
  const o = x as Record<string, unknown>
  const id = typeof o.id === 'string' && /^[\w-]{1,64}$/.test(o.id) ? o.id : null
  const firm = str(o.firm, FIELD_LIMITS.firm)
  if (!id || !firm) return null
  const notes = typeof o.notes === 'string' ? o.notes : ''
  const next = !('program' in o) && dateOrNull(o.next)
  return {
    id,
    firm,
    program: PROGRAMS.find((p) => p.id === o.program)?.id ?? PROGRAMS[0].id,
    role: str(o.role, FIELD_LIMITS.role),
    stage: STAGES.find((s) => s.id === o.stage)?.id ?? 'not-applied',
    opens: dateOrNull(o.opens),
    closes: dateOrNull(o.closes),
    lastYear: dateOrNull(o.lastYear),
    applied: dateOrNull(o.applied),
    latest: str(o.latest, FIELD_LIMITS.latest),
    locations: str(o.locations, FIELD_LIMITS.locations),
    coverLetter: COVER_LETTER.find((c) => c.id === o.coverLetter)?.id ?? '',
    link: cleanLink(o.link) ?? '',
    notes: (next ? `${notes}${notes ? '\n' : ''}Next date: ${next}` : notes).slice(
      0,
      FIELD_LIMITS.notes,
    ),
    ...(o.starred === true && { starred: true }),
    updated:
      typeof o.updated === 'number' && Number.isFinite(o.updated) ? Math.max(0, o.updated) : 0,
  }
}

// Whether applications are open today, by the dates the student has: open from its opening day
// through its closing day, upcoming before it opens, closed after it closes; unknown without an
// opening day (a closing day alone doesn't say it has opened).
export type OpenStatus = 'open' | 'upcoming' | 'closed' | 'unknown'
export function openStatus(
  { opens, closes }: Pick<Application, 'opens' | 'closes'>,
  today = dayKey(Date.now()),
): OpenStatus {
  if (closes && closes < today) return 'closed'
  if (opens && opens > today) return 'upcoming'
  return opens ? 'open' : 'unknown'
}

// Opened in the last week (and still open): what "Recently opened" means in the tracker.
const RECENT_DAYS = 7
export function recentlyOpened(
  app: Pick<Application, 'opens' | 'closes'>,
  today = dayKey(Date.now()),
): boolean {
  if (openStatus(app, today) !== 'open' || !app.opens) return false
  const [y, m, d] = today.split('-').map(Number)
  return app.opens > dayKey(new Date(y, m - 1, d - RECENT_DAYS).getTime())
}

// A day as "23 Oct 26": one width for every date, so the date columns line up.
export const dayLabel = (date: string) => {
  const [y, m, d] = date.split('-').map(Number)
  return new Date(y, m - 1, d).toLocaleDateString('en-GB', {
    day: '2-digit',
    month: 'short',
    year: '2-digit',
  })
}

// The places in an entry's locations, split where the student listed several.
export const placesOf = (locations: string) =>
  locations
    .split(/[,;/]/)
    .map((p) => p.trim())
    .filter(Boolean)

// Saved as { v: 2, items } (v: 1 before programs); an id seen twice keeps its first entry.
export function readApplications(saved: unknown): Application[] {
  const list = (saved as { items?: unknown } | null)?.items
  if (!Array.isArray(list)) return []
  const seen = new Set<string>()
  return list
    .map(readItem)
    .filter((a): a is Application => !!a && !seen.has(a.id) && !!seen.add(a.id))
    .slice(0, FIELD_LIMITS.count)
}

let items: Application[] = []
const listeners = new Set<() => void>()

// What's saved now (another tab may have changed it since this one read it). Text that isn't
// JSON is set aside under its own key before anything is written over it; with storage blocked,
// this tab's copy is all there is.
function fromDisk(): Application[] {
  let raw: string | null
  try {
    raw = localStorage.getItem(KEY)
  } catch {
    return items
  }
  if (!raw) return []
  try {
    return readApplications(JSON.parse(raw))
  } catch {
    try {
      localStorage.setItem(`${KEY}-unreadable`, raw)
    } catch {
      // Nowhere to keep it; it is still left in place until the next save.
    }
    return []
  }
}
if (typeof window !== 'undefined') {
  items = fromDisk()
  window.addEventListener('storage', (event) => {
    if (event.key !== KEY && event.key !== null) return
    // Another tab saved: with nothing pending here, its list is what's kept now.
    if (!unsaved) {
      items = fromDisk()
      listeners.forEach((l) => l())
      return
    }
    // This tab has a change that wasn't saved: keep it on top of the other tab's list (the newer
    // version of an entry wins) and try saving again. Only entries changed here while unsaved are
    // kept, so one the other tab deleted stays deleted.
    const disk = fromDisk()
    const mine = new Map(items.filter((a) => changed.has(a.id)).map((a) => [a.id, a]))
    const onDisk = new Set(disk.map((a) => a.id))
    const merged = [
      ...disk.map((a) => {
        const own = mine.get(a.id)
        return own && own.updated > a.updated ? own : a
      }),
      ...[...mine.values()].filter((a) => !onDisk.has(a.id)),
    ]
    write(merged.filter((a) => !removed.has(a.id)).slice(0, FIELD_LIMITS.count))
  })
}

// Saves the whole list. Each change builds it from what's saved (`latest`), not this tab's copy, so
// two open tabs each keep the other's entries; after a failed save, from this tab's copy, so the
// change that wasn't saved isn't lost by the next one.
let unsaved = false
// Ids removed in this tab and not saved yet, so another tab's list doesn't bring them back.
const removed = new Set<string>()
// Ids added or changed in this tab and not saved yet, the only entries of this tab's copy that a
// merge with another tab's list keeps.
const changed = new Set<string>()
const latest = () => (unsaved ? items : fromDisk())
function write(list: Application[]) {
  items = list
  try {
    localStorage.setItem(KEY, JSON.stringify({ v: 2, items }))
    unsaved = false
    removed.clear()
    changed.clear()
  } catch {
    // Storage can be blocked or full; the change still holds in this tab, and the page says so.
    unsaved = true
  }
  listeners.forEach((l) => l())
}
// False while the last change couldn't be saved in this browser.
export const applicationsSaved = () => !unsaved

const newId = () => `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 8)}`

// Adds an application (no id) or replaces the one with this id (re-added if another tab removed
// it). Returns what was saved, or null when it has no firm, its link isn't an http(s) address, or
// there are already FIELD_LIMITS.count of them.
export function saveApplication(draft: ApplicationDraft, now = Date.now()): Application | null {
  const link = cleanLink(draft.link)
  if (link === null) return null
  const saved = readItem({ ...draft, link, id: draft.id ?? newId(), updated: now })
  if (!saved) return null
  const list = latest()
  if (list.some((a) => a.id === saved.id)) write(list.map((a) => (a.id === saved.id ? saved : a)))
  else if (list.length < FIELD_LIMITS.count) write([...list, saved])
  else return null
  if (unsaved) changed.add(saved.id)
  return saved
}

export function removeApplication(id: string) {
  removed.add(id)
  write(latest().filter((a) => a.id !== id))
}

// Follows a firm in a program, or stops; its entry is made when the student has none yet. `app` is
// the entry itself, for a row of a firm that has several in the program.
export function toggleStar(
  firm: string,
  program: ProgramId,
  app = items.find((a) => a.program === program && firmKey(a.firm) === firmKey(firm)),
) {
  const { starred, ...rest } = app ?? blankApplication(firm, program)
  return saveApplication({ ...rest, ...(!starred && { starred: true }) })
}

export const currentApplications = () => items
export const useApplications = () =>
  useSyncExternalStore(
    (l) => {
      listeners.add(l)
      return () => listeners.delete(l)
    },
    currentApplications,
    currentApplications,
  )
