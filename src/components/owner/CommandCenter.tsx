import { ChartColumn, RotateCw, X } from 'lucide-react'
import { useEffect, useState, type KeyboardEvent, type ReactNode } from 'react'
import { REASONS } from '@/components/questions/reportReasons'
import { brandButton, quietButton } from '@/components/shared/buttons'
import { Modal } from '@/components/shared/Modal'
import { segmentTab, segmentTrack } from '@/components/shared/segmented'
import { navigate } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { cn, rovingTabs } from '@/lib/utils'

// The owner's command center: how students use the app (resume-builder/store.py summary()), and
// what they report. Students are a random browser ID, never a name. Hosted, it reads with the owner
// key this browser holds (the same one ownerFetch sends); on the owner's own computer it's open.

type Totals = Record<
  | 'students'
  | 'newStudents'
  | 'returning'
  | 'activeSeconds'
  | 'questions'
  | 'drills'
  | 'aiMessages'
  | 'mocks',
  number
>
type Band = 'Shaky' | 'Almost There' | 'Nailed It'
type Report = {
  receivedAt: string
  id: string
  type: 'question' | 'app'
  target: string
  reason: string
  details: string
  pseudonym: string | null
}
type Summary = {
  days: number
  since: string
  totals: Totals
  journey: { step: string; students: number }[]
  daily: { day: string; students: number; seconds: number }[]
  pages: { page: string; seconds: number; views: number; students: number }[]
  questions: {
    target: string
    seconds: number
    views: number
    students: number
    reveals: number
    drills: number
    bands: Record<Band, number>
    markedWeak: number
  }[]
  bands: Record<Band, number>
  students: {
    visitor: string
    firstSeen: string
    lastSeen: string
    days: number
    seconds: number
    questions: number
    drills: number
  }[]
  reports: Report[]
}
type Activity = {
  events: {
    at: string
    name: string
    page: string
    target: string | null
    value: number | null
    detail: string | null
  }[]
  reports: Report[]
}

const RANGES = [7, 30, 90] as const
const BANDS: { band: Band; color: string }[] = [
  { band: 'Shaky', color: 'bg-level-hard' },
  { band: 'Almost There', color: 'bg-level-medium' },
  { band: 'Nailed It', color: 'bg-level-easy' },
]
const PAGE_LABEL: Record<string, string> = {
  'question-bank': 'Questions',
  coaching: 'Study sessions',
  'mock-interviews': 'Mock interviews',
  'report-card': 'Home',
  'resume-builder': 'Resume Builder',
  coach: 'AI Coach',
  ask: 'Ask',
  books: 'Books',
  'practice-tools': 'Practice tools',
  'paper-lbo': 'Paper LBO',
  networking: 'Networking',
}
const AI_LABEL: Record<string, string> = {
  ask: 'Ask',
  coach: 'drill coach',
  study: 'study session',
  mock: 'mock interview',
  resume: 'Resume Builder',
}
const REASON_LABEL: Record<string, string> = Object.fromEntries(
  [...REASONS.question, ...REASONS.app].map(([id, label]) => [id, label]),
)

function duration(seconds: number) {
  const h = Math.floor(seconds / 3600)
  const m = Math.floor((seconds % 3600) / 60)
  return h ? `${h}h ${m}m` : m ? `${m}m` : `${seconds}s`
}
const day = (iso: string) =>
  new Date(iso.length === 10 ? `${iso}T00:00:00Z` : iso).toLocaleDateString('en-US', {
    month: 'short',
    day: 'numeric',
    timeZone: 'UTC',
  })
function ago(iso: string) {
  const minutes = Math.round((Date.now() - Date.parse(iso)) / 60_000)
  return minutes < 60
    ? `${Math.max(1, minutes)}m ago`
    : minutes < 1440
      ? `${Math.round(minutes / 60)}h ago`
      : day(iso)
}
const student = (id: string | null) => (id ? `Student ${id.slice(0, 6)}` : 'Unknown student')

async function ownerGet<T>(path: string): Promise<{ status: number; data?: T }> {
  let key: string | null = null
  try {
    key = localStorage.getItem('wsp-owner-key')
  } catch {
    /* Blocked storage: ask for the key below. */
  }
  try {
    const response = await fetch(path, {
      headers: key ? { 'X-WSP-Owner': key } : {},
      credentials: 'same-origin',
      cache: 'no-store',
      redirect: 'error',
    })
    return response.ok
      ? { status: 200, data: (await response.json()) as T }
      : { status: response.status }
  } catch {
    return { status: 0 }
  }
}

export function CommandCenter() {
  const [days, setDays] = useState<(typeof RANGES)[number]>(30)
  const [summary, setSummary] = useState<Summary | null>(null)
  const [status, setStatus] = useState<'loading' | 'ready' | 'key' | 'nodb' | 'error'>('loading')
  const [load, setLoad] = useState(0)
  const [visitor, setVisitor] = useState<string | null>(null)

  useEffect(() => {
    let live = true
    void ownerGet<Summary>(`/api/owner/summary?days=${days}`).then(({ status, data }) => {
      if (!live) return
      if (data) setSummary(data)
      setStatus(data ? 'ready' : status === 403 ? 'key' : status === 503 ? 'nodb' : 'error')
    })
    return () => {
      live = false
    }
  }, [days, load])

  const refresh = () => {
    setStatus('loading')
    setLoad((n) => n + 1)
  }
  const t = summary?.totals
  const studentDays = summary?.daily.reduce((sum, d) => sum + d.students, 0) ?? 0
  const reportsInRange = summary?.reports.filter((r) => r.receivedAt.slice(0, 10) >= summary.since)

  return (
    <div className="mx-auto w-full pt-8 pb-16">
      <div className="flex flex-wrap items-end justify-between gap-x-6 gap-y-3">
        <div className="min-w-0">
          <h1 className="flex items-center gap-2.5 text-ink-strong">
            <ChartColumn aria-hidden="true" strokeWidth={1.75} />
            Command center
          </h1>
          <p className="mt-1 text-[13.5px] text-muted">
            How students use Wall Street Prep Interview Prep. Days are in UTC.
          </p>
        </div>
        {(status === 'ready' || summary) && (
          <div className="flex items-center gap-2">
            <div role="tablist" aria-label="Range" className={segmentTrack} {...rovingTabs}>
              {RANGES.map((r) => (
                <button
                  key={r}
                  type="button"
                  role="tab"
                  aria-selected={days === r}
                  tabIndex={days === r ? 0 : -1}
                  onClick={() => {
                    setStatus('loading')
                    setDays(r)
                  }}
                  className={segmentTab(days === r)}
                >
                  {r} days
                </button>
              ))}
            </div>
            <button
              type="button"
              onClick={refresh}
              aria-label="Refresh"
              title="Refresh"
              className={cn(
                quietButton,
                'flex size-11 items-center justify-center text-icon-muted',
              )}
            >
              <RotateCw aria-hidden="true" className="size-4" strokeWidth={2} />
            </button>
          </div>
        )}
      </div>

      {status === 'key' ? (
        <OwnerKey onSaved={refresh} />
      ) : status === 'nodb' ? (
        <Notice>
          No database is connected, so there is no usage or feedback to show yet. It appears here
          once the server has a <code className="font-mono text-[13px]">DATABASE_URL</code>.
        </Notice>
      ) : status === 'error' && !summary ? (
        <Notice>
          Couldn’t load usage.{' '}
          <button type="button" onClick={refresh} className="font-medium text-brand underline">
            Try again
          </button>
        </Notice>
      ) : !summary || !t ? (
        <p className="mt-10 text-[14px] text-muted">Loading usage…</p>
      ) : (
        <div
          className={cn(
            'transition-opacity motion-reduce:transition-none',
            status === 'loading' && 'opacity-60',
          )}
          aria-busy={status === 'loading'}
        >
          {status === 'error' && (
            <p role="alert" className="mt-4 text-[13px] text-weak">
              Couldn’t refresh; showing the last loaded numbers.
            </p>
          )}
          <dl className="mt-7 grid grid-cols-2 gap-px overflow-hidden rounded-xl border border-card-border bg-card-border sm:grid-cols-4">
            <Stat label="Active students" value={t.students.toLocaleString()} />
            <Stat label="New students" value={t.newStudents.toLocaleString()} />
            <Stat label="Came back another day" value={t.returning.toLocaleString()} />
            <Stat label="Active time" value={duration(t.activeSeconds)} />
            <Stat
              label="Per student, per day"
              value={studentDays ? duration(Math.round(t.activeSeconds / studentDays)) : '—'}
            />
            <Stat label="Questions practiced" value={t.questions.toLocaleString()} />
            <Stat label="Drills scored" value={t.drills.toLocaleString()} />
            <Stat label="AI turns" value={t.aiMessages.toLocaleString()} />
          </dl>

          {t.students === 0 && (
            <p className="mt-6 text-[14px] text-muted">
              No student activity in the last {summary.days} days yet.
            </p>
          )}

          <div className="mt-6 grid gap-4 lg:grid-cols-2">
            <Card title="Active students by day">
              <Columns
                label="Active students"
                data={summary.daily.map((d) => ({ day: d.day, value: d.students }))}
                format={(n) => `${n.toLocaleString()} ${n === 1 ? 'student' : 'students'}`}
              />
            </Card>
            <Card title="Active time by day">
              <Columns
                label="Active time"
                data={summary.daily.map((d) => ({ day: d.day, value: d.seconds }))}
                format={duration}
              />
            </Card>
            <Card title="Where the time goes">
              {summary.pages.length ? (
                <Bars
                  rows={summary.pages.map((p) => ({
                    key: p.page,
                    label: PAGE_LABEL[p.page] ?? p.page,
                    value: p.seconds,
                    text: `${duration(p.seconds)} · ${p.students.toLocaleString()} ${p.students === 1 ? 'student' : 'students'}`,
                  }))}
                />
              ) : (
                <Empty>No time recorded yet.</Empty>
              )}
            </Card>
            <Card title="How far students got">
              {t.students ? (
                <Bars
                  max={t.students}
                  rows={summary.journey.map((j) => ({
                    key: j.step,
                    label: j.step,
                    value: j.students,
                    text: `${j.students.toLocaleString()} · ${Math.round((j.students / t.students) * 100)}%`,
                  }))}
                />
              ) : (
                <Empty>No students yet.</Empty>
              )}
            </Card>
          </div>

          <Section
            title="Questions"
            aside={
              <BandBar
                bands={summary.bands}
                label={`Drill results in the last ${summary.days} days`}
              />
            }
          >
            {summary.questions.length ? (
              <Table
                head={[
                  'Question',
                  'Active time',
                  'Views',
                  'Per view',
                  'Revealed',
                  'Drill results',
                  'Marked weak',
                ]}
                narrow={[0, 1, 5]}
                rows={summary.questions.map((q) => ({
                  key: q.target,
                  cells: [
                    <a
                      key="question"
                      href={`${PAGE_PATH['question-bank']}/${q.target}`}
                      onClick={(e) => {
                        e.preventDefault()
                        navigate(`${PAGE_PATH['question-bank']}/${q.target}`)
                      }}
                      className="font-medium text-brand hover:underline"
                    >
                      {q.target}
                    </a>,
                    duration(q.seconds),
                    q.views.toLocaleString(),
                    q.views ? duration(Math.round(q.seconds / q.views)) : '—',
                    q.reveals.toLocaleString(),
                    q.drills ? <BandBar key="bands" bands={q.bands} compact /> : '—',
                    q.markedWeak.toLocaleString(),
                  ],
                }))}
              />
            ) : (
              <Empty>No questions opened yet.</Empty>
            )}
          </Section>

          <Section title="Students">
            {summary.students.length ? (
              <Table
                head={['Student', 'Last seen', 'Days active', 'Active time', 'Questions', 'Drills']}
                narrow={[0, 1, 3]}
                rows={summary.students.map((s) => ({
                  key: s.visitor,
                  cells: [
                    <button
                      key="student"
                      type="button"
                      onClick={() => setVisitor(s.visitor)}
                      className="font-medium text-brand hover:underline"
                    >
                      {student(s.visitor)}
                    </button>,
                    ago(s.lastSeen),
                    s.days.toLocaleString(),
                    duration(s.seconds),
                    s.questions.toLocaleString(),
                    s.drills.toLocaleString(),
                  ],
                }))}
              />
            ) : (
              <Empty>No students yet.</Empty>
            )}
          </Section>

          <Section
            title="Reports and feedback"
            aside={
              <span className="text-[13px] text-muted">
                {reportsInRange?.length.toLocaleString()} in the last {summary.days} days
              </span>
            }
          >
            {summary.reports.length ? (
              <Reports reports={summary.reports} onStudent={setVisitor} />
            ) : (
              <Empty>No reports or feedback yet.</Empty>
            )}
          </Section>
        </div>
      )}
      {visitor && <StudentActivity visitor={visitor} onClose={() => setVisitor(null)} />}
    </div>
  )
}

function Stat({ label, value }: { label: string; value: string }) {
  return (
    <div className="flex min-w-0 flex-col-reverse gap-1 bg-surface px-4 py-3.5">
      <dt className="text-[12.5px] leading-snug text-muted">{label}</dt>
      <dd className="text-[22px] leading-tight font-semibold tracking-[-0.02em] text-ink-strong tabular-nums">
        {value}
      </dd>
    </div>
  )
}

function Card({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section className="min-w-0 rounded-xl border border-card-border bg-surface p-4 sm:p-5">
      <h2 className="text-[15px] font-semibold text-ink-strong">{title}</h2>
      <div className="mt-3">{children}</div>
    </section>
  )
}

function Section({
  title,
  aside,
  children,
}: {
  title: string
  aside?: ReactNode
  children: ReactNode
}) {
  return (
    <section className="mt-10">
      <div className="flex flex-wrap items-center justify-between gap-x-6 gap-y-2">
        <h2 className="text-[17px] font-semibold text-ink-strong">{title}</h2>
        {aside}
      </div>
      <div className="mt-3">{children}</div>
    </section>
  )
}

function Notice({ children }: { children: ReactNode }) {
  return <p className="mt-10 max-w-[62ch] text-[14.5px] leading-relaxed text-ink">{children}</p>
}

function Empty({ children }: { children: ReactNode }) {
  return <p className="py-3 text-[13.5px] text-muted">{children}</p>
}

// Days as columns from one baseline; hovering or the arrow keys pick a day for the readout above.
function Columns({
  label,
  data,
  format,
}: {
  label: string
  data: { day: string; value: number }[]
  format: (n: number) => string
}) {
  const [at, setAt] = useState<number | null>(null)
  const max = Math.max(...data.map((d) => d.value))
  const shown = data[at ?? data.length - 1]
  const step = (e: KeyboardEvent) => {
    const moves: Record<string, number> = { ArrowLeft: -1, ArrowRight: 1 }
    if (e.key === 'Home' || e.key === 'End') setAt(e.key === 'Home' ? 0 : data.length - 1)
    else if (moves[e.key])
      setAt((i) => Math.min(data.length - 1, Math.max(0, (i ?? data.length - 1) + moves[e.key])))
    else return
    e.preventDefault()
  }
  return (
    <figure>
      <p className="text-[13px] text-muted">
        {day(shown.day)} ·{' '}
        <span className="font-semibold text-ink-strong">{format(shown.value)}</span>
      </p>
      <div className="mt-2 text-[11.5px] text-muted tabular-nums">{max ? format(max) : ''}</div>
      <div
        role="img"
        tabIndex={0}
        aria-label={`${label} by day; the arrow keys read each day above.`}
        onKeyDown={step}
        onPointerLeave={() => setAt(null)}
        onBlur={() => setAt(null)}
        className="flex h-32 items-end gap-0.5 border-y border-card-border"
      >
        {data.map((d, i) => (
          <div
            key={d.day}
            onPointerEnter={() => setAt(i)}
            className="flex h-full min-w-0 flex-1 items-end justify-center"
          >
            <div
              className={cn(
                'w-full max-w-6 rounded-t-[4px] bg-chart transition-opacity motion-reduce:transition-none',
                at !== null && at !== i && 'opacity-50',
              )}
              style={{ height: max ? `${(d.value / max) * 100}%` : 0 }}
            />
          </div>
        ))}
      </div>
      <div className="mt-1.5 flex justify-between text-[11.5px] text-muted">
        <span>{day(data[0].day)}</span>
        <span>{day(data[data.length - 1].day)}</span>
      </div>
      <table className="sr-only">
        <caption>{label} by day</caption>
        <tbody>
          {data.map((d) => (
            <tr key={d.day}>
              <th scope="row">{day(d.day)}</th>
              <td>{format(d.value)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </figure>
  )
}

function Bars({
  rows,
  max = Math.max(1, ...rows.map((r) => r.value)),
}: {
  rows: { key: string; label: string; value: number; text: string }[]
  max?: number
}) {
  return (
    <ul className="space-y-3">
      {rows.map((r) => (
        <li key={r.key}>
          <div className="flex items-baseline justify-between gap-3 text-[13px]">
            <span className="min-w-0 text-ink">{r.label}</span>
            <span className="shrink-0 text-muted tabular-nums">{r.text}</span>
          </div>
          <div
            aria-hidden="true"
            className="mt-1.5 h-2.5 rounded-r-[4px] bg-chart"
            style={{ width: `${(r.value / max) * 100}%` }}
          />
        </li>
      ))}
    </ul>
  )
}

// The three drill bands as one bar split by share, in the bands' own colors, always with a legend.
function BandBar({
  bands,
  label,
  compact,
}: {
  bands: Record<Band, number>
  label?: string
  compact?: boolean
}) {
  const total = BANDS.reduce((sum, b) => sum + bands[b.band], 0)
  if (!total) return null
  const legend = BANDS.map((b) => `${bands[b.band]} ${b.band}`).join(', ')
  return (
    <div
      className={cn('min-w-0', compact ? 'w-28' : 'w-full max-w-sm')}
      title={compact ? legend : undefined}
    >
      {label && <p className="mb-1.5 text-[12.5px] text-muted">{label}</p>}
      <div role="img" aria-label={legend} className="flex h-2.5 gap-0.5">
        {BANDS.filter((b) => bands[b.band]).map((b, i, shown) => (
          <div
            key={b.band}
            className={cn(
              b.color,
              i === 0 && 'rounded-l-[4px]',
              i === shown.length - 1 && 'rounded-r-[4px]',
            )}
            style={{ width: `${(bands[b.band] / total) * 100}%` }}
          />
        ))}
      </div>
      {!compact && (
        <ul className="mt-2 flex flex-wrap gap-x-4 gap-y-1 text-[12.5px] text-muted">
          {BANDS.map((b) => (
            <li key={b.band} className="flex items-center gap-1.5">
              <span aria-hidden="true" className={cn('size-2 rounded-full', b.color)} />
              {b.band}{' '}
              <span className="text-ink tabular-nums">{bands[b.band].toLocaleString()}</span>
            </li>
          ))}
        </ul>
      )}
    </div>
  )
}

// A plain table; on phones only the `narrow` columns stay, so nothing scrolls sideways.
function Table({
  head,
  rows,
  narrow,
}: {
  head: string[]
  rows: { key: string; cells: ReactNode[] }[]
  narrow: number[]
}) {
  const hide = (i: number) => !narrow.includes(i) && 'max-sm:hidden'
  return (
    <div className="rounded-xl border border-card-border bg-surface">
      <table className="w-full text-left text-[13.5px]">
        <thead>
          <tr className="border-b border-card-border text-[12px] text-muted">
            {head.map((h, i) => (
              <th
                key={h}
                scope="col"
                className={cn('px-4 py-2.5 font-medium', i && 'text-right', hide(i))}
              >
                {h}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map((r) => (
            <tr key={r.key} className="border-b border-card-border last:border-0">
              {r.cells.map((c, i) => (
                <td
                  key={i}
                  className={cn(
                    'px-4 py-2.5 text-ink tabular-nums',
                    i ? 'text-right [&>div]:ml-auto' : '',
                    hide(i),
                  )}
                >
                  {c}
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}

function Reports({ reports, onStudent }: { reports: Report[]; onStudent: (id: string) => void }) {
  return (
    <ul className="rounded-xl border border-card-border bg-surface">
      {reports.map((r) => (
        <li key={r.id} className="border-b border-card-border px-4 py-3 last:border-0">
          <div className="flex flex-wrap items-baseline gap-x-2 gap-y-0.5 text-[13px]">
            <span className="font-semibold text-ink-strong">
              {r.type === 'question' ? (
                <a
                  href={`${PAGE_PATH['question-bank']}/${r.target}`}
                  onClick={(e) => {
                    e.preventDefault()
                    navigate(`${PAGE_PATH['question-bank']}/${r.target}`)
                  }}
                  className="text-brand hover:underline"
                >
                  {r.target}
                </a>
              ) : (
                'Feedback'
              )}
            </span>
            <span className="text-ink">{REASON_LABEL[r.reason] ?? r.reason}</span>
            <span className="text-muted">
              · {r.type === 'app' && <>{r.target} · </>}
              {ago(r.receivedAt)}
            </span>
            {r.pseudonym && (
              <button
                type="button"
                onClick={() => onStudent(r.pseudonym!)}
                className="ml-auto text-[12.5px] text-brand hover:underline"
              >
                {student(r.pseudonym)}
              </button>
            )}
          </div>
          {r.details && (
            <p className="mt-1 max-w-[75ch] text-[13.5px] leading-relaxed whitespace-pre-line text-card-body">
              {r.details}
            </p>
          )}
        </li>
      ))}
    </ul>
  )
}

function describe(e: Activity['events'][number]) {
  const name = e.target ?? PAGE_LABEL[e.page] ?? e.page
  switch (e.name) {
    case 'view':
      return `${duration(e.value ?? 0)} on ${name}`
    case 'reveal':
      return `Revealed the answer to ${e.target}`
    case 'mark':
      return e.detail === 'starred'
        ? `${e.value ? 'Starred' : 'Unstarred'} ${e.target}`
        : `${e.value ? 'Marked' : 'Cleared'} ${e.target} ${e.detail === 'weak' ? 'Weak' : 'Mastered'}`
    case 'drill':
      return `Drilled ${e.target}: ${e.detail}`
    case 'ai':
      return `AI turn in ${AI_LABEL[e.detail ?? ''] ?? 'the AI Coach'}`
    case 'session':
      return `${e.detail === 'finish' ? 'Finished' : 'Started'} study session ${e.target}`
    case 'mock':
      return e.detail === 'finish'
        ? `Finished a mock interview, average ${((e.value ?? 0) / 10).toFixed(1)}/10`
        : 'Started a mock interview'
    default:
      return e.name
  }
}

// One student's recent activity, newest first, in a drawer over the page.
function StudentActivity({ visitor, onClose }: { visitor: string; onClose: () => void }) {
  const [activity, setActivity] = useState<Activity | null | 'error'>(null)
  useEffect(() => {
    let live = true
    void ownerGet<Activity>(`/api/owner/visitor?id=${encodeURIComponent(visitor)}`).then(
      ({ data }) => live && setActivity(data ?? 'error'),
    )
    return () => {
      live = false
    }
  }, [visitor])
  return (
    <Modal label={`${student(visitor)} activity`} drawer onClose={onClose}>
      <div className="relative flex h-full w-[420px] max-w-full flex-col border-l border-card-border bg-surface shadow-lg">
        <div className="flex items-center justify-between gap-3 px-5 pt-4 pb-3">
          <h2 className="text-[15px] font-semibold text-ink-strong">{student(visitor)}</h2>
          <button
            type="button"
            aria-label="Close activity"
            data-close
            className="touch-target flex size-7 items-center justify-center rounded-md text-icon-muted hover:bg-row hover:text-ink-strong"
          >
            <X className="size-4" strokeWidth={2} />
          </button>
        </div>
        <div className="min-h-0 flex-1 overflow-y-auto border-t border-card-border px-5 pb-6">
          {activity === null ? (
            <Empty>Loading…</Empty>
          ) : activity === 'error' ? (
            <Empty>Couldn’t load this student’s activity.</Empty>
          ) : (
            <>
              {activity.reports.length > 0 && (
                <div className="mt-4">
                  <h3 className="text-[13px] font-semibold text-ink-strong">Their reports</h3>
                  <ul className="mt-1.5 space-y-2">
                    {activity.reports.map((r) => (
                      <li key={r.id} className="text-[13px] leading-snug text-ink">
                        <span className="font-medium">
                          {r.type === 'question' ? r.target : 'Feedback'}
                        </span>{' '}
                        {REASON_LABEL[r.reason] ?? r.reason}
                        {r.details && <span className="text-card-body">: {r.details}</span>}
                      </li>
                    ))}
                  </ul>
                </div>
              )}
              <h3 className="mt-4 text-[13px] font-semibold text-ink-strong">Recent activity</h3>
              {activity.events.length ? (
                <ol className="mt-1">
                  {activity.events.map((e, i) => (
                    <li
                      key={i}
                      className="flex gap-3 border-b border-card-border py-2 text-[13px] last:border-0"
                    >
                      <time dateTime={e.at} className="w-20 shrink-0 text-muted tabular-nums">
                        {day(e.at)}{' '}
                        {new Date(e.at).toLocaleTimeString('en-US', {
                          hour: 'numeric',
                          minute: '2-digit',
                          timeZone: 'UTC',
                        })}
                      </time>
                      <span className="min-w-0 text-ink">{describe(e)}</span>
                    </li>
                  ))}
                </ol>
              ) : (
                <Empty>No activity recorded.</Empty>
              )}
            </>
          )}
        </div>
      </div>
    </Modal>
  )
}

// Hosted, the owner pastes the key once; it stays in this browser (as ownerFetch reads it), and a
// browser holding it never counts as a student.
function OwnerKey({ onSaved }: { onSaved: () => void }) {
  const [key, setKey] = useState('')
  return (
    <form
      className="mt-10 max-w-md"
      onSubmit={(e) => {
        e.preventDefault()
        try {
          localStorage.setItem('wsp-owner-key', key.trim())
        } catch {
          /* Blocked storage: the next load asks again. */
        }
        onSaved()
      }}
    >
      <p className="text-[14.5px] leading-relaxed text-ink">
        This page is for the owner of this Wall Street Prep workspace. Enter the owner key to see
        usage and feedback.
      </p>
      <label htmlFor="owner-key" className="mt-5 block text-[13px] font-semibold text-ink-strong">
        Owner key
      </label>
      <div className="mt-1.5 flex gap-2">
        <input
          id="owner-key"
          type="password"
          required
          autoComplete="off"
          value={key}
          onChange={(e) => setKey(e.target.value)}
          className="min-h-11 min-w-0 flex-1 rounded-lg border border-control-border bg-surface px-3 text-[14px] text-ink"
        />
        <button
          type="submit"
          className={cn(brandButton, 'min-h-11 px-5 text-[14px] font-semibold')}
        >
          Show usage
        </button>
      </div>
    </form>
  )
}
