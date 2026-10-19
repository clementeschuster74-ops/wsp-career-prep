import { ChartColumn, LogOut, RotateCw } from 'lucide-react'
import { useEffect, useId, useState } from 'react'
import { brandButton, quietButton } from '@/components/shared/buttons'
import { OWNER_FLAG } from '@/lib/analytics'
import { navigate, useLocation } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { cn } from '@/lib/utils'
import {
  ago,
  byTopic,
  duration,
  ownerGet,
  ownerPost,
  PAGE_LABEL,
  REASON_LABEL,
  score,
  studentName,
  useCatalog,
  type Measure,
  type QuestionStats,
  type Report,
  type Summary,
} from './data'
import { StudentPage } from './StudentPage'
import {
  BandBar,
  Bars,
  Card,
  Choice,
  Columns,
  Empty,
  Heatmap,
  Measured,
  Notice,
  QuestionCell,
  Section,
  Stat,
  Stats,
  Table,
} from './ui'

// The owner's command center (resume-builder/store.py): how students use the app and how they do,
// overall and (?student=) one at a time, and what they report. Nothing in the app links here for a
// student; hosted, it asks for the owner's password (WSP_OWNER_PASSWORD) and reads with the session
// that opens. On the owner's own computer without a password set, it's open.

const RANGES = [7, 30, 90] as const
type QuestionSort = 'time' | 'score' | 'weak'
const shown = (m: Measure | undefined, format: (v: number) => string) =>
  !m || m.value === null ? null : format(m.value)

export function CommandCenter() {
  const { params } = useLocation()
  const visitor = params.get('student')
  const [days, setDays] = useState<(typeof RANGES)[number]>(30)
  const [role, setRole] = useState('')
  const [sort, setSort] = useState<QuestionSort>('time')
  const [atRisk, setAtRisk] = useState(false)
  const [summary, setSummary] = useState<Summary | null>(null)
  const [status, setStatus] = useState<'loading' | 'ready' | 'signin' | 'nodb' | 'error'>('loading')
  const [load, setLoad] = useState(0)
  const catalog = useCatalog()

  useEffect(() => {
    let live = true
    const query = new URLSearchParams({ days: String(days), ...(role ? { role } : {}) })
    void ownerGet<Summary>(`/api/owner/summary?${query}`).then(({ status, data }) => {
      if (!live) return
      if (data) setSummary(data)
      setStatus(data ? 'ready' : status === 403 ? 'signin' : status === 503 ? 'nodb' : 'error')
    })
    return () => {
      live = false
    }
  }, [days, role, load])

  const reload = (change: () => void) => {
    setStatus('loading')
    change()
  }
  const openStudent = (id: string) => {
    navigate(`${PAGE_PATH['command-center']}?student=${encodeURIComponent(id)}`)
    window.scrollTo(0, 0)
  }
  const signOut = async () => {
    await ownerPost('/api/owner/sign-out', {})
    setSummary(null)
    reload(() => setLoad((n) => n + 1))
  }
  if (status === 'signin') return <SignIn onSignedIn={() => reload(() => setLoad((n) => n + 1))} />
  if (visitor)
    return <StudentPage visitor={visitor} onBack={() => navigate(PAGE_PATH['command-center'])} />

  const t = summary?.totals
  const studentDays = summary?.daily.reduce((sum, d) => sum + d.students, 0) ?? 0
  const reportsInRange = summary?.reports.filter((r) => r.receivedAt.slice(0, 10) >= summary.since)
  const topics = summary && catalog ? byTopic(summary.questions, catalog.topicOf) : []
  const firstTry = (q: QuestionStats) => q.learning?.firstScore.value ?? null
  const questions = [...(summary?.questions ?? [])]
    .filter((q) => sort !== 'score' || firstTry(q) !== null)
    .filter((q) => sort !== 'weak' || q.markedWeak)
    .sort((a, b) =>
      sort === 'time'
        ? b.seconds - a.seconds
        : sort === 'score'
          ? firstTry(a)! - firstTry(b)! || b.drills - a.drills
          : b.markedWeak - a.markedWeak,
    )
    .slice(0, 25)
  const risky = summary?.students.filter((s) => s.atRisk.length) ?? []
  const students = atRisk ? risky : (summary?.students ?? [])

  return (
    <div className="mx-auto w-full pt-8 pb-16">
      <div className="flex flex-wrap items-end justify-between gap-x-6 gap-y-3">
        <div className="min-w-0">
          <h1 className="flex items-center gap-2.5 text-ink-strong">
            <ChartColumn aria-hidden="true" strokeWidth={1.75} />
            Command center
          </h1>
          <p className="mt-1 text-[13.5px] text-muted">
            How students use Wall Street Prep Interview Prep, and how they do. Days are in UTC.
          </p>
        </div>
        {summary && (
          <div className="flex flex-wrap items-center gap-2">
            <Choice
              label="Range"
              value={days}
              onChange={(d) => d !== days && reload(() => setDays(d))}
              options={RANGES.map((r) => ({ value: r, label: `${r} days` }))}
            />
            <label className="sr-only" htmlFor="command-role">
              Role
            </label>
            <select
              id="command-role"
              value={role}
              onChange={(e) => {
                const next = e.target.value
                reload(() => setRole(next))
              }}
              className="min-h-11 rounded-lg border border-control-border bg-surface px-3 text-[13.5px] text-ink"
            >
              <option value="">All roles</option>
              {summary.roles.map((r) => (
                <option key={r.role} value={r.role}>
                  {r.role} ({r.students})
                </option>
              ))}
            </select>
            <button
              type="button"
              onClick={() => reload(() => setLoad((n) => n + 1))}
              aria-label="Refresh"
              title="Refresh"
              className={cn(
                quietButton,
                'flex size-11 items-center justify-center text-icon-muted',
              )}
            >
              <RotateCw aria-hidden="true" className="size-4" strokeWidth={2} />
            </button>
            {signedIn() && (
              <button
                type="button"
                onClick={() => void signOut()}
                aria-label="Sign out"
                title="Sign out"
                className={cn(
                  quietButton,
                  'flex size-11 items-center justify-center text-icon-muted',
                )}
              >
                <LogOut aria-hidden="true" className="size-4" strokeWidth={2} />
              </button>
            )}
          </div>
        )}
      </div>

      {status === 'nodb' ? (
        <Notice>
          No database is connected, so there is no usage or feedback to show yet. It appears here
          once the server has a <code className="font-mono text-[13px]">DATABASE_URL</code>.
        </Notice>
      ) : status === 'error' && !summary ? (
        <Notice>
          Couldn’t load usage.{' '}
          <button
            type="button"
            onClick={() => reload(() => setLoad((n) => n + 1))}
            className="font-medium text-brand underline"
          >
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
          <Stats>
            <Stat label="Active students" value={t.students.toLocaleString()} />
            <Stat label="New students" value={t.newStudents.toLocaleString()} />
            <Stat label="Came back another day" value={t.returning.toLocaleString()} />
            <Stat label="Active time" value={duration(t.activeSeconds)} />
            <Stat
              label="Per student, per day"
              value={studentDays ? duration(Math.round(t.activeSeconds / studentDays)) : '—'}
              n={studentDays}
            />
            <Stat label="Questions practiced" value={t.questions.toLocaleString()} />
            <Stat label="Drills scored" value={t.drills.toLocaleString()} />
            <Stat label="Average drill score" value={score(t.averageScore)} n={t.drills} />
            <Stat label="AI turns" value={t.aiMessages.toLocaleString()} />
            <Stat label="Mock interviews finished" value={t.mocks.toLocaleString()} />
          </Stats>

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
            <Card
              title="When students practice"
              aside={<span className="text-[12.5px] text-muted">UTC</span>}
            >
              <Heatmap cells={summary.hours} />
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
                    text: `${j.students.toLocaleString()} of ${t.students.toLocaleString()} · ${Math.round((j.students / t.students) * 100)}%`,
                  }))}
                />
              ) : (
                <Empty>No students yet.</Empty>
              )}
            </Card>
            <Card title="Drill results">
              {t.drills ? (
                <BandBar bands={summary.bands} label={`${t.drills.toLocaleString()} drills`} />
              ) : (
                <Empty>No drills yet.</Empty>
              )}
            </Card>
          </div>

          <Section
            title="Topics"
            aside={<span className="text-[13px] text-muted">Lowest average score first</span>}
          >
            {topics.length ? (
              <Table
                head={['Topic', 'Questions', 'Active time', 'Drills', 'Average score', 'Results']}
                narrow={[0, 2, 4]}
                rows={topics.map((x) => ({
                  key: x.topic,
                  cells: [
                    <span key="topic" className="font-medium">
                      {x.topic}
                    </span>,
                    x.questions.toLocaleString(),
                    duration(x.seconds),
                    x.drills.toLocaleString(),
                    score(x.averageScore),
                    <BandBar key="bands" bands={x.bands} compact />,
                  ],
                }))}
              />
            ) : (
              <Empty>{catalog ? 'No questions opened yet.' : 'Loading topics…'}</Empty>
            )}
          </Section>

          <Section
            title="Questions"
            aside={
              <Choice
                label="Sort questions"
                value={sort}
                onChange={setSort}
                options={[
                  { value: 'time', label: 'Most time' },
                  { value: 'score', label: 'Lowest first try' },
                  { value: 'weak', label: 'Most marked weak' },
                ]}
              />
            }
          >
            {questions.length ? (
              <>
                <Table
                  head={[
                    'Question',
                    'Topic',
                    'Active time',
                    'Students',
                    'Drills',
                    'First try',
                    'Key points hit',
                    'Tries to Nailed It',
                    'Discrimination',
                    'Results',
                    'Marked weak',
                  ]}
                  narrow={[0, 2, 5]}
                  rows={questions.map((q) => {
                    const l = q.learning
                    return {
                      key: q.target,
                      cells: [
                        <QuestionCell
                          key="q"
                          number={q.target}
                          info={catalog?.byNumber(q.target)}
                        />,
                        catalog?.topicOf(q.target) ?? '',
                        duration(q.seconds),
                        q.students.toLocaleString(),
                        q.drills.toLocaleString(),
                        <Measured
                          key="first"
                          value={shown(l?.firstScore, score)}
                          n={l?.firstScore.n ?? 0}
                        />,
                        <Measured
                          key="points"
                          value={shown(l?.pointsHit, (v) => `${Math.round(v * 100)}%`)}
                          n={l?.pointsHit.n ?? 0}
                        />,
                        <Measured
                          key="nailed"
                          value={shown(l?.toNailedIt, (v) => v.toFixed(1))}
                          n={l?.toNailedIt.n ?? 0}
                          of={l?.students}
                        />,
                        <Measured
                          key="discrimination"
                          value={shown(l?.discrimination, (v) => v.toFixed(2).replace('-', '−'))}
                          n={l?.discrimination.n ?? 0}
                        />,
                        <BandBar key="bands" bands={q.bands} compact />,
                        q.markedWeak.toLocaleString(),
                      ],
                    }
                  })}
                />
                <p className="mt-2 text-[12.5px] text-muted">
                  First try, key points hit and tries count each student’s first drill on a question
                  in this range. Discrimination, from −1 to 1, is how closely a first try tracks the
                  same student’s first tries elsewhere; it shows from 30 drills by 15 students.
                </p>
              </>
            ) : (
              <Empty>
                {sort === 'score'
                  ? 'No first tries in this range yet.'
                  : sort === 'weak'
                    ? 'No question marked weak yet.'
                    : 'No questions opened yet.'}
              </Empty>
            )}
          </Section>

          <Section
            title="Students"
            aside={
              <Choice
                label="Show students"
                value={atRisk ? 'risk' : 'all'}
                onChange={(v) => setAtRisk(v === 'risk')}
                options={[
                  { value: 'all', label: 'All' },
                  { value: 'risk', label: `At risk (${risky.length})` },
                ]}
              />
            }
          >
            {students.length ? (
              <Table
                head={[
                  'Student',
                  'Role',
                  'Last seen',
                  'Days active',
                  'Active time',
                  'Questions',
                  'Drills',
                  'Average score',
                ]}
                narrow={[0, 2, 7]}
                rows={students.map((s) => ({
                  key: s.visitor,
                  cells: [
                    <div key="student" className="max-w-[46ch] min-w-0">
                      <button
                        type="button"
                        onClick={() => openStudent(s.visitor)}
                        className="min-h-11 text-left font-medium text-brand hover:underline"
                      >
                        {studentName(s.visitor, s.name)}
                      </button>
                      {s.atRisk.length > 0 && (
                        <p className="-mt-2 pb-1 text-[12.5px] leading-snug text-ink">
                          At risk: {s.atRisk.join(' · ')}
                        </p>
                      )}
                    </div>,
                    s.role ?? '—',
                    ago(s.lastSeen),
                    s.days.toLocaleString(),
                    duration(s.seconds),
                    s.questions.toLocaleString(),
                    s.drills.toLocaleString(),
                    score(s.averageScore),
                  ],
                }))}
              />
            ) : (
              <Empty>{atRisk ? 'No student looks at risk.' : 'No students yet.'}</Empty>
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
              <Reports reports={summary.reports} onStudent={openStudent} />
            ) : (
              <Empty>No reports or feedback yet.</Empty>
            )}
          </Section>
        </div>
      )}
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
                className="ml-auto min-h-11 text-[12.5px] text-brand hover:underline"
              >
                {studentName(r.pseudonym, r.name)}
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

// This browser signed in here once: it never counts as a student, and the profile card links here.
const signedIn = () => {
  try {
    return !!localStorage.getItem(OWNER_FLAG)
  } catch {
    return false
  }
}

const SIGN_IN_ERROR: Record<number, string> = {
  401: 'That password isn’t right.',
  429: 'Too many tries. Wait 10 minutes, then try again.',
  503: 'Sign-in isn’t set up on this server yet.',
}

// The owner's password opens a 12-hour session (an HttpOnly cookie, so no script on the page can
// read it).
function SignIn({ onSignedIn }: { onSignedIn: () => void }) {
  const [password, setPassword] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const errorId = useId()
  return (
    // The page column is the app's full width; the form keeps a short line of its own.
    <div className="mx-auto w-full pt-16 pb-16">
      <div className="mx-auto max-w-sm">
        <h1 className="text-ink-strong">Sign in</h1>
        <form
          className="mt-6"
          onSubmit={async (e) => {
            e.preventDefault()
            setBusy(true)
            const status = await ownerPost('/api/owner/sign-in', { password })
            setBusy(false)
            if (status !== 200) {
              setError(
                SIGN_IN_ERROR[status] ?? 'Couldn’t sign in. Check the connection and try again.',
              )
              return
            }
            try {
              localStorage.setItem(OWNER_FLAG, '1')
            } catch {
              /* Blocked storage: this browser may count as a student. */
            }
            onSignedIn()
          }}
        >
          <label
            htmlFor="owner-password"
            className="block text-[13px] font-semibold text-ink-strong"
          >
            Password
          </label>
          <input
            id="owner-password"
            type="password"
            required
            autoFocus
            autoComplete="current-password"
            value={password}
            onChange={(e) => {
              setPassword(e.target.value)
              setError('')
            }}
            aria-invalid={!!error}
            aria-describedby={error ? errorId : undefined}
            className="mt-1.5 block min-h-11 w-full rounded-lg border border-control-border bg-surface px-3 text-[14px] text-ink"
          />
          {error && (
            <p id={errorId} role="alert" className="mt-2 text-[13px] text-weak">
              {error}
            </p>
          )}
          <button
            type="submit"
            disabled={busy}
            className={cn(brandButton, 'mt-4 min-h-11 w-full px-5 text-[14px] font-semibold')}
          >
            {busy ? 'Signing in…' : 'Sign in'}
          </button>
        </form>
      </div>
    </div>
  )
}
