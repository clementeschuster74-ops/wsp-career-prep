import { useSyncExternalStore } from 'react'
import { dayKey } from './activity'
import { FIELD_LIMITS, PROGRAMS, dateOrNull, type ProgramId } from './applications'
import { firmKey, listedFirm } from './firms'
import { usLocation } from './usLocations'

// The banks' own job boards, as the gateway's tracker feed collects them (GET /api/tracker,
// resume-builder/tracker_feeds.py: several boards per bank where it has them, postings kept after
// they close with the day they went, and each one's application deadline when the board gives it),
// sorted into the Applications tracker's programs. An older gateway without it: the Resume
// Builder's feed (POST /api/jobs, runtime/resume/job_catalog.py), which has neither. Read only:
// nothing about the student is sent, and nothing here is written into their applications. The
// last good result is kept in this browser so the tracker shows it at once and when the feed
// can't be reached (the single-file build, a dev server without the workspace, an outage). The
// tracker is for the US: a posting only abroad is left out, and one in several places shows its US
// ones (usLocation).
const KEY = 'job-feeds'
const STALE_MS = 30 * 60_000
// Older than this (the gateway's own stale mark), a feed still shows its postings but no longer
// says which firms it read, so a firm that opened since is never shown as "Not open".
const TRUSTED_MS = 6 * 3600_000
const MAX_POSTINGS = 2000

export type FeedPosting = {
  id: string
  firm: string
  program: ProgramId
  role: string
  url: string
  location: string
  opened: string | null
  // The application deadline, or the day the posting came down; and whether it has
  closes: string | null
  closed: boolean
}
export type FeedState = {
  status: 'loading' | 'ready' | 'unavailable'
  updatedAt: number
  firms: ReadonlySet<string>
  postings: readonly FeedPosting[]
}
type Feeds = Pick<FeedState, 'updatedAt' | 'firms' | 'postings'>
export type JobFeedSnapshot = FeedState & {
  /** True whenever an API refresh is running, including with cached data shown. */
  isRefreshing: boolean
  /** A refresh can fail while the last good feed remains available. */
  refreshError: string | null
  /** Local time (ms) at which the last successful API response was received. */
  lastFetchedAt: number
}

// Feed names of a listed firm that firmKey alone doesn't match. Exact names only: a loose match
// would put Citizens' postings under Citi. Greenhill is part of Mizuho, and its postings say so.
const ALIASES = new Map([
  [firmKey('Moelis & Co.'), 'Moelis & Company'],
  [firmKey('Greenhill'), 'Mizuho'],
])
const trackerFirm = (company: string) =>
  listedFirm(ALIASES.get(firmKey(company)) ?? company)?.name ?? null

// Which program a posting's title is for; null skips it. Written against the banks' live feeds
// (October 2026). In order: insight programs need no year; other teams and levels (associates,
// research, trading, technology...) are skipped; then summer, full-time, or a plain internship
// that isn't off-cycle. Summer and full-time need exactly one year, 2027 or 2028. "Class of 2028"
// is when the student graduates, so it only counts when the title has no other year: that
// class's summer is 2027 and its full-time start 2028. No year is ever guessed beyond that.
const INSIGHT =
  /\binsights? (?:days?|week|program(?:me)?|event|series|session)s?\b|\bearly insights?\b|\bdiscovery (?:days?|program(?:me)?|series)\b|\b(?:sophomore|freshman|first[- ]year)s? (?:program(?:me)?|insight|summit|series|day|leadership)\b|\bspring (?:insight|week|program(?:me)?)\b/i
const OTHER =
  /\b(?:associate|vice president|vp|director|md|principal|(?<!rising )senior|experienced|lateral|attorney|legal|counsel|recruit\w*|talent|consultant|wealth|asset management|research|trading|strats?|quant\w*|operations|compliance|technology(?!,? (?:(?:&|and) )?media| investment banking)|software|engineer\w*|it|data|marketing|hr|hospitality|conference|graphic|facilities|accounting|controller|audit|business development|business transformation|continuous improvement|coordinator|public relations|design|client services|shadow)\b/i
const SUMMER = /\bsummer\b/i
const FULL_TIME =
  /\bfull[- ]?time\b|\bnew analyst\b|\bgraduate (?:program(?:me)?|analyst)\b|\bcampus analyst\b|\bfinancial analyst\b.*\bclass of\b/i
const INTERNSHIP = /\bintern(?:ship)?s?\b/i
const OFF_CYCLE =
  /off[- ]?cycle|seasonal|placement|long[- ]term|year[- ]round|\d+\s*[-–]?\s*months?|\bq[1-4]\b|\b(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\b/i
const CLASS_OF = /\bclass of\s*(20\d\d)\b/gi

export function programOf(title: string): ProgramId | null {
  if (INSIGHT.test(title)) return 'insight'
  if (OTHER.test(title)) return null
  const kind = SUMMER.test(title)
    ? 'sa'
    : FULL_TIME.test(title)
      ? 'ft'
      : INTERNSHIP.test(title) && !OFF_CYCLE.test(title)
        ? 'sa'
        : null
  if (!kind) return null
  const years = new Set(title.replace(CLASS_OF, '').match(/\b20\d\d\b/g))
  const classOf = [...title.matchAll(CLASS_OF)].map((m) => Number(m[1]))
  if (!years.size && classOf.length === 1) years.add(String(classOf[0] - (kind === 'sa' ? 1 : 0)))
  const year = years.size === 1 ? [...years][0] : ''
  return year === '2027' || year === '2028' ? `${kind}-${year}` : null
}

const daysBefore = (ms: number, n: number) => {
  const d = new Date(ms)
  d.setDate(d.getDate() - n)
  return dayKey(d.getTime())
}

// The day a posting opened, when the feed says exactly. Workday writes "Posted Today",
// "Posted Yesterday", "Posted 3 Days Ago" or "Posted 30+ Days Ago", counted from when its source
// last refreshed (refreshed: ms, 0 when that isn't known for sure); the other feeds give ISO
// dates or nothing. Greenhouse's date is when the posting was last edited, not when it opened,
// so it isn't used.
function openedOn(posted: string, url: string, refreshed: number): string | null {
  const text = posted.trim()
  if (/^\d{4}-\d{2}-\d{2}$/.test(text)) return dateOrNull(text)
  if (/^\d{4}-\d{2}-\d{2}T/.test(text)) {
    const host = new URL(url).hostname
    if (host.endsWith('greenhouse.io') || new URL(url).searchParams.has('gh_jid')) return null
    const at = Date.parse(text)
    return Number.isFinite(at) ? dayKey(at) : null
  }
  if (!refreshed) return null
  if (/^posted today$/i.test(text)) return daysBefore(refreshed, 0)
  if (/^posted yesterday$/i.test(text)) return daysBefore(refreshed, 1)
  const ago = /^posted (\d{1,2}) days? ago$/i.exec(text)
  return ago ? daysBefore(refreshed, Number(ago[1])) : null
}

const str = (x: unknown, max: number) => (typeof x === 'string' ? x.trim().slice(0, max) : '')
const rows = (x: unknown) =>
  Array.isArray(x)
    ? x.filter((r): r is Record<string, unknown> => !!r && typeof r === 'object')
    : []
const httpsUrl = (x: unknown) => {
  if (typeof x !== 'string' || x.length > FIELD_LIMITS.link) return null
  try {
    return new URL(x).protocol === 'https:' ? x : null
  } catch {
    return null
  }
}

// One posting as saved in the cache, checked again on the way back in.
function readPosting(x: unknown): FeedPosting | null {
  const p = (x ?? {}) as Record<string, unknown>
  const id = typeof p.id === 'string' && /^[a-f0-9]{24}$/.test(p.id) ? p.id : ''
  const firm = typeof p.firm === 'string' ? listedFirm(p.firm)?.name : undefined
  const program = PROGRAMS.find((g) => g.id === p.program)?.id
  const role = str(p.role, 200)
  const url = httpsUrl(p.url)
  const location = usLocation(str(p.location, 300), role)
  if (!id || !firm || !program || !role || !url || location === null) return null
  return {
    id,
    firm,
    program,
    role,
    url,
    location,
    opened: dateOrNull(p.opened),
    closes: dateOrNull(p.closes),
    closed: p.closed === true,
  }
}

type Source = { firm: string; company: string; at: number; ok: boolean }
const REQUEST_TIMEOUT_MS = 30_000
const RETRY_BASE_MS = 10_000
const WARMING_MS = 20_000
const RETRY_MAX_MS = 5 * 60_000
const CLOCK_SKEW_MS = 5 * 60_000

function record(value: unknown): Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : {}
}

// The feed sends seconds with a fraction (1792827345.908596), so the milliseconds are rounded.
function timestampMs(seconds: unknown, now: number): number {
  if (typeof seconds !== 'number' || !Number.isFinite(seconds) || seconds <= 0) return 0
  const ms = Math.round(seconds * 1_000)
  return Number.isSafeInteger(ms) && ms <= now + CLOCK_SKEW_MS ? ms : 0
}

function validOpeningDate(value: string | null, today: string): string | null {
  if (!value || !/^\d{4}-\d{2}-\d{2}$/.test(value) || value > today) return null
  const parsed = Date.parse(`${value}T00:00:00.000Z`)
  return Number.isFinite(parsed) && new Date(parsed).toISOString().slice(0, 10) === value
    ? value
    : null
}

export function readFeeds(data: unknown, now = Date.now()): Feeds {
  const d = record(data)
  const sources: Source[] = rows(d.sources).flatMap((s) => {
    if (s.firmType !== 'ib' || s.coverage !== 'live' || typeof s.company !== 'string') return []
    const firm = trackerFirm(s.company)
    return firm
      ? [{ firm, company: s.company, at: timestampMs(s.updatedAt, now), ok: !s.error }]
      : []
  })

  // A company is read when EVERY live board succeeded with a valid timestamp: then no posting in a
  // program means none is open there. Its relative dates ("Posted 3 Days Ago", the Resume Builder's
  // feed) count only when all those timestamps fall on one calendar day as well.
  const coverage = new Map<
    string,
    { firm: string; at: number; day: string; read: boolean; sameDay: boolean }
  >()
  for (const source of sources) {
    const previous = coverage.get(source.company)
    const day = source.at ? dayKey(source.at) : ''
    const valid = source.ok && source.at > 0
    coverage.set(source.company, {
      firm: source.firm,
      at: previous ? Math.min(previous.at || source.at, source.at || previous.at) : source.at,
      day: previous?.day ?? day,
      read: valid && (!previous || previous.read),
      sameDay: !previous || (previous.sameDay && previous.day === day),
    })
  }

  const firms = new Set<string>()
  const refreshedAt = new Map<string, number>()
  for (const [company, info] of coverage) {
    if (!info.read || !info.at) continue
    firms.add(info.firm)
    if (info.sameDay) refreshedAt.set(company, info.at)
  }

  const today = dayKey(now)
  const seen = new Set<string>()
  const postings: FeedPosting[] = []
  for (const job of rows(d.jobs)) {
    const company = typeof job.company === 'string' ? job.company : ''
    const firm = job.firmType === 'ib' ? trackerFirm(company) : null
    const role = str(job.role, 200)
    const program = role ? programOf(role) : null
    const url = httpsUrl(job.url)
    const id = typeof job.id === 'string' && /^[a-f0-9]{24}$/.test(job.id) ? job.id : ''
    const location = usLocation(str(job.location, 300), role)
    if (!firm || !program || !url || !id || location === null || seen.has(id)) continue

    const candidate = openedOn(str(job.posted, 80), url, refreshedAt.get(company) ?? 0)
    const opened = validOpeningDate(candidate, today)
    seen.add(id)
    postings.push({
      id,
      firm,
      program,
      role,
      url,
      location,
      opened,
      closes: dateOrNull(str(job.closes, 10)),
      closed: job.closed === true,
    })
    if (postings.length >= MAX_POSTINGS) break
  }

  return { updatedAt: Math.max(0, ...refreshedAt.values()), firms, postings }
}

export function postingsFor(
  postings: readonly FeedPosting[],
  firm: string,
  program: ProgramId,
): FeedPosting[] {
  return postings
    .filter((p) => p.firm === firm && p.program === program)
    .sort(
      (a, b) =>
        Number(a.closed) - Number(b.closed) ||
        (b.opened ?? '').localeCompare(a.opened ?? '') ||
        a.role.localeCompare(b.role, undefined, { sensitivity: 'base' }),
    )
}

// Saved as { v: 1, fetchedAt: ms, data: { updatedAt, firms: string[], postings } }, checked again
// on the way back in. A damaged copy is reported and ignored (the next load replaces it).
function readCache(now = Date.now()): (Feeds & { fetchedAt: number }) | null {
  try {
    const saved = record(JSON.parse(localStorage.getItem(KEY) ?? 'null'))
    const data = record(saved.data)
    if (saved.v !== 1 || !Array.isArray(data.postings) || !Array.isArray(data.firms)) return null
    const firms = new Set(
      data.firms.flatMap((f) =>
        typeof f === 'string' && listedFirm(f) ? [listedFirm(f)!.name] : [],
      ),
    )
    const postings = data.postings
      .slice(0, MAX_POSTINGS)
      .map(readPosting)
      .filter((p): p is FeedPosting => !!p)
    const ms = (x: unknown) =>
      typeof x === 'number' && Number.isSafeInteger(x) && x > 0 && x <= now + CLOCK_SKEW_MS ? x : 0
    return { updatedAt: ms(data.updatedAt), firms, postings, fetchedAt: ms(saved.fetchedAt) }
  } catch (error) {
    console.warn('Saved job postings could not be read; waiting for the feed.', error)
    return null
  }
}

let state: JobFeedSnapshot = {
  status: 'loading',
  updatedAt: 0,
  firms: new Set(),
  postings: [],
  isRefreshing: false,
  refreshError: null,
  lastFetchedAt: 0,
}
let started = false
let lastAttempt = 0
let retryDelay = 0
let retryTimer: ReturnType<typeof setTimeout> | undefined
const listeners = new Set<() => void>()
const set = (patch: Partial<JobFeedSnapshot>) => {
  state = { ...state, ...patch }
  listeners.forEach((l) => l())
}

// One request at a time. A failure keeps the last good feed shown, is reported in the console
// and in refreshError, and is retried after 10 seconds, doubling up to 5 minutes, while the page
// is in view (coming back to it retries at once).
async function load() {
  if (state.isRefreshing) return
  clearTimeout(retryTimer)
  lastAttempt = Date.now()
  set({ isRefreshing: true })
  try {
    let res = await fetch('/api/tracker', { signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS) })
    if (res.status === 404)
      res = await fetch('/api/jobs', {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ refresh: false }),
        signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
      })
    if (!res.ok) throw new Error(`The job feed answered ${res.status}.`)
    const data = record(await res.json())
    if (!Array.isArray(data.jobs) || !Array.isArray(data.sources))
      throw new Error('The job feed sent no jobs list.')
    // Just after a deploy the gateway hasn't read any board yet (every updatedAt 0) and fills in
    // within a minute: keep what's shown and ask again shortly, rather than show nothing.
    if (data.sources.length && rows(data.sources).every((x) => !x.updatedAt)) {
      retryTimer = setTimeout(() => void load(), WARMING_MS)
      return set({ isRefreshing: false })
    }
    const feeds = readFeeds(data)
    const lastFetchedAt = Date.now()
    retryDelay = 0
    set({ status: 'ready', ...feeds, isRefreshing: false, refreshError: null, lastFetchedAt })
    try {
      localStorage.setItem(
        KEY,
        JSON.stringify({
          v: 1,
          fetchedAt: lastFetchedAt,
          data: { ...feeds, firms: [...feeds.firms] },
        }),
      )
    } catch (error) {
      console.warn(
        'Job postings could not be saved in this browser; this tab still shows them.',
        error,
      )
    }
  } catch (error) {
    console.warn('Job postings could not be loaded; showing the last saved ones.', error)
    retryDelay = Math.min(retryDelay ? retryDelay * 2 : RETRY_BASE_MS, RETRY_MAX_MS)
    if (document.visibilityState === 'visible')
      retryTimer = setTimeout(() => void load(), retryDelay)
    set({
      status: state.status === 'loading' ? 'unavailable' : state.status,
      ...(Date.now() - state.lastFetchedAt > TRUSTED_MS && { firms: new Set<string>() }),
      isRefreshing: false,
      refreshError: error instanceof Error ? error.message : String(error),
    })
  }
}

function start() {
  if (started || typeof window === 'undefined') return
  started = true
  // The single-file build opens from disk, where there is no feed to ask.
  if (location.protocol === 'file:') return set({ status: 'unavailable' })
  const cached = readCache()
  if (cached) {
    const { fetchedAt, ...feeds } = cached
    const old = Date.now() - fetchedAt > TRUSTED_MS
    set({
      status: 'ready',
      ...feeds,
      ...(old && { firms: new Set<string>() }),
      lastFetchedAt: fetchedAt,
    })
  }
  void load()
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState !== 'visible') return clearTimeout(retryTimer)
    if (state.refreshError || Date.now() - lastAttempt > STALE_MS) void load()
  })
}

const subscribe = (l: () => void) => {
  listeners.add(l)
  start()
  return () => listeners.delete(l)
}
const read = () => state
export const useJobFeeds = () => useSyncExternalStore(subscribe, read, read)
