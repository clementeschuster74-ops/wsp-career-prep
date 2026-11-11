import {
  ChartColumn,
  ClipboardCopy,
  Download,
  FileJson,
  LogOut,
  RotateCw,
  Sheet,
} from 'lucide-react'
import { useEffect, useId, useState } from 'react'
import { ActionMenu } from '@/components/shared/ActionMenu'
import { brandButton, quietButton } from '@/components/shared/buttons'
import { OWNER_FLAG } from '@/lib/analytics'
import { navigate, useLocation } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { saveFile } from '@/lib/saveFile'
import { cn } from '@/lib/utils'
import {
  ago,
  AI_SURFACE,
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
import { change, chatBrief, exportJson, localZone, studentsCsv } from './insights'
import { StudentPage } from './StudentPage'
import {
  AudienceCard,
  BandBar,
  Bars,
  Card,
  Choice,
  Columns,
  Empty,
  Heatmap,
  Kpi,
  Measured,
  Notice,
  PeakHours,
  QuestionCell,
  Retention,
  Section,
  Table,
  WeekBars,
} from './ui'

// The owner's command center (resume-builder/store.py): how students use the app and how they do,
// overall and (?student=) one at a time, and what they report. Nothing in the app links here for a
// student; hosted, it asks for the owner's password (WSP_OWNER_PASSWORD) and reads with the session
// that opens. On the owner's own computer without a password set, it's open.

const RANGES = [7, 30, 90] as const
const people = (n: number) => `${n.toLocaleString()} ${n === 1 ? 'student' : 'students'}`
const fileName = (s: Summary) =>
  `wall-street-prep-usage-${new Date().toISOString().slice(0, 10)}-${s.days}-days${s.role ? `-${s.role.toLowerCase().replace(/[^a-z]+/g, '-')}` : ''}`
const zone = `Your time (${localZone().name})`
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
  const [daily, setDaily] = useState<'students' | 'time'>('students')
  const [copied, setCopied] = useState(false)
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
  const p = summary?.previous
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
        <h1 className="flex min-w-0 items-center gap-2.5 text-ink-strong">
          <ChartColumn aria-hidden="true" strokeWidth={1.75} />
          Command center
        </h1>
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
            {/* Everything here, for ChatGPT or a program: the summary with what each field means,
                the students as a sheet, or a brief to paste */}
            <span role="status" className="text-[13px] text-progress">
              {copied ? 'Copied' : ''}
            </span>
            <ActionMenu
              label="Export data"
              icon={<Download aria-hidden="true" className="size-4.5" strokeWidth={2} />}
              className={cn(quietButton, 'size-11 text-icon-muted')}
              actions={[
                {
                  icon: FileJson,
                  label: 'Download all data (JSON)',
                  onSelect: () =>
                    saveFile(exportJson(summary), `${fileName(summary)}.json`, 'application/json'),
                },
                {
                  icon: Sheet,
                  label: 'Download students (CSV)',
                  onSelect: () =>
                    saveFile(studentsCsv(summary), `${fileName(summary)}-students.csv`, 'text/csv'),
                },
                {
                  icon: ClipboardCopy,
                  label: 'Copy brief for ChatGPT',
                  onSelect: () =>
                    void navigator.clipboard?.writeText(chatBrief(summary, topics)).then(() => {
                      setCopied(true)
                      setTimeout(() => setCopied(false), 2500)
                    }),
                },
              ]}
            />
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
          {/* The range's headline figures, each with its change from the range before */}
          <dl className="mt-7 grid grid-cols-2 gap-px overflow-hidden rounded-card border border-card-border bg-card-border sm:grid-cols-4 2xl:grid-cols-8">
            <Kpi
              label="Practicing students"
              value={(t.practicing ?? t.students).toLocaleString()}
              pct={change(t.practicing ?? 0, p?.practicing)}
              days={summary.days}
            />
            <Kpi
              label="Active students"
              value={t.students.toLocaleString()}
              pct={change(t.students, p?.students)}
              days={summary.days}
            />
            <Kpi
              label="New students"
              value={t.newStudents.toLocaleString()}
              pct={change(t.newStudents, p?.newStudents)}
              days={summary.days}
            />
            <Kpi
              label="Came back another day"
              value={t.returning.toLocaleString()}
              days={summary.days}
            />
            <Kpi
              label="Drills scored"
              value={t.drills.toLocaleString()}
              pct={change(t.drills, p?.drills)}
              days={summary.days}
            />
            <Kpi
              label="AI turns"
              value={t.aiMessages.toLocaleString()}
              pct={change(t.aiMessages, p?.aiMessages)}
              days={summary.days}
            />
            <Kpi
              label="Mocks finished"
              value={t.mocks.toLocaleString()}
              pct={change(t.mocks, p?.mocks)}
              days={summary.days}
            />
            <Kpi
              label="Active time"
              value={duration(t.activeSeconds)}
              pct={change(t.activeSeconds, p?.activeSeconds)}
              days={summary.days}
            />
          </dl>

          {t.students === 0 && (
            <p className="mt-6 text-[14px] text-muted">
              No student activity in the last {summary.days} days yet.
            </p>
          )}

          {/* A bento of twelve columns: each row's lead chart takes eight, its companion four */}
          <div className="mt-4 grid gap-4 lg:grid-cols-12">
            <Card title="Students each week" className="lg:col-span-8">
              {summary.weekly?.length ? (
                <WeekBars weeks={summary.weekly} />
              ) : (
                <Columns
                  label="Active students"
                  data={summary.daily.map((d) => ({ day: d.day, value: d.students }))}
                  format={people}
                />
              )}
            </Card>
            <Card title="Who’s around" className="lg:col-span-4">
              {summary.audience ? (
                <AudienceCard a={summary.audience} />
              ) : (
                <Empty>Shows once the server is updated.</Empty>
              )}
            </Card>
            <Card
              title="Every day"
              className="lg:col-span-8"
              aside={
                <Choice
                  label="Daily measure"
                  value={daily}
                  onChange={setDaily}
                  options={[
                    { value: 'students', label: 'Students' },
                    { value: 'time', label: 'Active time' },
                  ]}
                />
              }
            >
              <Columns
                key={daily}
                label={daily === 'students' ? 'Active students' : 'Active time'}
                data={summary.daily.map((d) => ({
                  day: d.day,
                  value: daily === 'students' ? d.students : d.seconds,
                }))}
                format={daily === 'students' ? people : duration}
              />
              <p className="mt-3 text-[14px] text-ink">
                <span className="font-semibold text-ink-strong">
                  {studentDays ? duration(Math.round(t.activeSeconds / studentDays)) : '—'}
                </span>{' '}
                per student on a day they came
              </p>
            </Card>
            <Card title="How far students got" className="lg:col-span-4">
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
            <Card
              title="When students practice"
              className="lg:col-span-8"
              aside={<span className="text-[13px] text-muted">{zone}</span>}
            >
              <Heatmap cells={summary.hours} />
            </Card>
            <Card title="Peak hours" className="lg:col-span-4">
              <PeakHours cells={summary.hours} />
            </Card>
            <Card title="Retention by first week" className="lg:col-span-8">
              {summary.retention?.length ? (
                <Retention cohorts={summary.retention} />
              ) : (
                <Empty>No new students in the last eight weeks yet.</Empty>
              )}
            </Card>
            <Card title="Drill results" className="lg:col-span-4">
              {t.drills ? (
                <>
                  <BandBar bands={summary.bands} label={`${t.drills.toLocaleString()} drills`} />
                  <dl className="mt-4 grid grid-cols-2 gap-x-3 gap-y-4 border-t border-card-border pt-4">
                    <div className="flex flex-col-reverse">
                      <dt className="text-[13px] text-muted">Average score</dt>
                      <dd className="text-[22px] font-semibold text-ink-strong tabular-nums">
                        {score(t.averageScore)}
                      </dd>
                    </div>
                    <div className="flex flex-col-reverse">
                      <dt className="text-[13px] text-muted">Per practicing student</dt>
                      <dd className="text-[22px] font-semibold text-ink-strong tabular-nums">
                        {t.practicing ? (t.drills / t.practicing).toFixed(1) : '—'}
                      </dd>
                    </div>
                    <div className="flex flex-col-reverse">
                      <dt className="text-[13px] text-muted">Questions practiced</dt>
                      <dd className="text-[22px] font-semibold text-ink-strong tabular-nums">
                        {t.questions.toLocaleString()}
                      </dd>
                    </div>
                    <div className="flex flex-col-reverse">
                      <dt className="text-[13px] text-muted">Nailed It</dt>
                      <dd className="text-[22px] font-semibold text-ink-strong tabular-nums">
                        {Math.round((summary.bands['Nailed It'] / t.drills) * 100)}%
                      </dd>
                    </div>
                  </dl>
                </>
              ) : (
                <Empty>No drills yet.</Empty>
              )}
            </Card>
            <Card title="Where the time goes" className="lg:col-span-6">
              {summary.pages.length ? (
                <Bars
                  rows={summary.pages.map((pg) => ({
                    key: pg.page,
                    label: PAGE_LABEL[pg.page] ?? pg.page,
                    value: pg.seconds,
                    text: `${duration(pg.seconds)} · ${people(pg.students)}`,
                  }))}
                />
              ) : (
                <Empty>No time recorded yet.</Empty>
              )}
            </Card>
            <Card title="Where students ask the AI" className="lg:col-span-6">
              {summary.ai?.length ? (
                <Bars
                  rows={summary.ai.map((x) => ({
                    key: x.surface,
                    label: AI_SURFACE[x.surface] ?? x.surface,
                    value: x.turns,
                    text: `${x.turns.toLocaleString()} ${x.turns === 1 ? 'turn' : 'turns'}`,
                  }))}
                />
              ) : (
                <Empty>No AI turns yet.</Empty>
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
    <ul className="rounded-card border border-card-border bg-surface">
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
