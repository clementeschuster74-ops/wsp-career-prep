import { ArrowLeft } from 'lucide-react'
import { useEffect, useState } from 'react'
import { quietButton } from '@/components/shared/buttons'
import { cn } from '@/lib/utils'
import {
  ago,
  byTopic,
  day,
  describe,
  duration,
  ownerGet,
  REASON_LABEL,
  score,
  studentName,
  useCatalog,
  type Student,
  type StudentQuestion,
  type TopicStats,
} from './data'
import {
  BandBar,
  BandLabel,
  Card,
  Choice,
  Columns,
  Empty,
  Notice,
  QuestionCell,
  Section,
  Stat,
  Stats,
  Table,
} from './ui'

// One student, by their random browser ID: how much and when they practice, which topics and
// questions they do well or badly on, the key points their drills keep missing, their study
// concepts, mock interviews, reports and recent activity.
export function StudentPage({ visitor, onBack }: { visitor: string; onBack: () => void }) {
  const [student, setStudent] = useState<Student | null>(null)
  const [status, setStatus] = useState<'loading' | 'ready' | 'error'>('loading')
  const [sort, setSort] = useState<'time' | 'score'>('time')
  const [allEvents, setAllEvents] = useState(false)
  const catalog = useCatalog()

  useEffect(() => {
    let live = true
    void ownerGet<Student>(`/api/owner/visitor?id=${encodeURIComponent(visitor)}`).then(
      ({ data }) => {
        if (!live) return
        if (data) setStudent(data)
        setStatus(data ? 'ready' : 'error')
      },
    )
    return () => {
      live = false
    }
  }, [visitor])

  const back = (
    <button
      type="button"
      onClick={onBack}
      className={cn(quietButton, 'flex min-h-11 items-center gap-1.5 px-3 text-[13.5px] text-ink')}
    >
      <ArrowLeft aria-hidden="true" className="size-4" strokeWidth={2} />
      All students
    </button>
  )
  if (!student)
    return (
      <div className="mx-auto w-full pt-6 pb-16">
        {back}
        {status === 'error' ? (
          <Notice>Couldn’t load this student.</Notice>
        ) : (
          <p className="mt-10 text-[14px] text-muted">Loading…</p>
        )}
      </div>
    )

  const t = student.totals
  const drilled = student.questions.filter((q) => q.drills)
  const topics = catalog ? byTopic(drilled, catalog.topicOf) : []
  const strong = topics.filter((x) => (x.averageScore ?? 0) >= 8).reverse()
  const weak = topics.filter((x) => (x.averageScore ?? 10) < 8)
  const gaps = catalog ? missedPoints(student.questions, catalog.byNumber) : []
  const questions = [...student.questions]
    .filter((q) => q.views || q.drills)
    .sort((a, b) =>
      sort === 'time' ? b.seconds - a.seconds : (a.averageScore ?? 11) - (b.averageScore ?? 11),
    )
  const shaky = student.concepts.filter((c) => c.status === 'shaky')
  const understood = student.concepts.filter((c) => c.status === 'understood')
  const events = allEvents ? student.events : student.events.slice(0, 40)

  return (
    <div className="mx-auto w-full pt-6 pb-16">
      {back}
      <h1 className="mt-4 text-ink-strong">{studentName(student.visitor)}</h1>
      <p className="mt-1 text-[13.5px] text-muted">
        {[
          student.role,
          student.device && `on a ${student.device}`,
          student.firstSeen && `first seen ${day(student.firstSeen)}`,
          student.lastSeen && `last seen ${ago(student.lastSeen)}`,
        ]
          .filter(Boolean)
          .join(' · ')}
      </p>

      <Stats>
        <Stat label="Active time" value={duration(t.activeSeconds)} />
        <Stat label="Days active" value={t.days.toLocaleString()} />
        <Stat label="Questions practiced" value={t.questions.toLocaleString()} />
        <Stat label="Average drill score" value={score(t.averageScore)} />
        <Stat
          label="Mock interview average"
          value={t.mockAverage === null ? '—' : score(t.mockAverage / 10)}
        />
      </Stats>

      <div className="mt-6 grid gap-4 lg:grid-cols-2">
        <Card title="Active time, last 30 days">
          <Columns
            label="Active time"
            data={student.daily.map((d) => ({ day: d.day, value: d.seconds }))}
            format={duration}
          />
        </Card>
        <Card title="Drill results">
          {t.drills ? (
            <BandBar
              bands={drilled.reduce(
                (sum, q) => ({
                  Shaky: sum.Shaky + q.bands.Shaky,
                  'Almost There': sum['Almost There'] + q.bands['Almost There'],
                  'Nailed It': sum['Nailed It'] + q.bands['Nailed It'],
                }),
                { Shaky: 0, 'Almost There': 0, 'Nailed It': 0 },
              )}
              label={`${t.drills.toLocaleString()} drills on ${drilled.length.toLocaleString()} questions`}
            />
          ) : (
            <Empty>No drills yet. Scores show here once they drill a question.</Empty>
          )}
          {t.sessionsStarted > 0 && (
            <p className="mt-4 text-[13px] text-muted">
              Study sessions: {t.sessionsFinished} finished of {t.sessionsStarted} started.
            </p>
          )}
        </Card>
      </div>

      <Section title="Strengths and weaknesses">
        {topics.length ? (
          <div className="grid gap-4 lg:grid-cols-2">
            <Card
              title="Needs work"
              aside={<span className="text-[12.5px] text-muted">Weakest first</span>}
            >
              <TopicList topics={weak} empty="Nothing below 8/10 so far." />
            </Card>
            <Card
              title="Doing well"
              aside={<span className="text-[12.5px] text-muted">Strongest first</span>}
            >
              <TopicList topics={strong} empty="No topic at 8/10 or better yet." />
            </Card>
          </div>
        ) : (
          <Empty>{catalog ? 'No drills yet, so no scores by topic.' : 'Loading topics…'}</Empty>
        )}
      </Section>

      {gaps.length > 0 && (
        <Section title="Key points they miss">
          <ul className="rounded-xl border border-card-border bg-surface">
            {gaps.slice(0, 12).map((g) => (
              <li
                key={`${g.target}-${g.index}`}
                className="flex flex-wrap items-baseline gap-x-3 gap-y-1 border-b border-card-border px-4 py-3 text-[13.5px] last:border-0"
              >
                <span className="font-medium text-ink-strong">{g.target}</span>
                <span className="min-w-0 flex-1 text-ink">{g.point}</span>
                <span className="shrink-0 text-muted tabular-nums">
                  {g.missed
                    ? `missed in ${g.missed} of ${g.drills}${g.partial ? `, partly in ${g.partial}` : ''}`
                    : `partly made in ${g.partial} of ${g.drills}`}
                </span>
              </li>
            ))}
          </ul>
        </Section>
      )}

      <Section
        title="Questions"
        aside={
          <Choice
            label="Sort questions"
            value={sort}
            onChange={setSort}
            options={[
              { value: 'time', label: 'Most time' },
              { value: 'score', label: 'Lowest score' },
            ]}
          />
        }
      >
        {questions.length ? (
          <Table
            head={[
              'Question',
              'Topic',
              'Active time',
              'Views',
              'Drills',
              'Score, first → latest',
              'Latest',
              'Marked',
            ]}
            narrow={[0, 2, 6]}
            rows={questions.map((q) => ({
              key: q.target,
              cells: [
                <QuestionCell key="q" number={q.target} info={catalog?.byNumber(q.target)} />,
                catalog?.topicOf(q.target) ?? '',
                duration(q.seconds),
                q.views.toLocaleString(),
                q.drills.toLocaleString(),
                q.drills
                  ? q.drills > 1
                    ? `${q.firstScore} → ${q.latestScore}`
                    : `${q.latestScore}`
                  : '—',
                <BandLabel key="band" band={q.latestBand} />,
                q.marks.map((m) => m[0].toUpperCase() + m.slice(1)).join(', ') || '—',
              ],
            }))}
          />
        ) : (
          <Empty>No questions opened yet.</Empty>
        )}
      </Section>

      {student.concepts.length > 0 && (
        <Section title="Study concepts">
          <div className="grid gap-4 lg:grid-cols-2">
            <Card title={`Shaky (${shaky.length})`}>
              <ConceptList concepts={shaky} catalog={catalog} empty="None shaky." />
            </Card>
            <Card title={`Understood (${understood.length})`}>
              <ConceptList concepts={understood} catalog={catalog} empty="None yet." />
            </Card>
          </div>
        </Section>
      )}

      {student.mocks.length > 0 && (
        <Section title="Mock interviews">
          <Table
            head={['Finished', 'Average']}
            narrow={[0, 1]}
            rows={student.mocks.map((m) => ({
              key: m.at,
              cells: [day(m.at), m.average === null ? '—' : score(m.average / 10)],
            }))}
          />
        </Section>
      )}

      {student.reports.length > 0 && (
        <Section title="Their reports and feedback">
          <ul className="rounded-xl border border-card-border bg-surface">
            {student.reports.map((r) => (
              <li
                key={r.id}
                className="border-b border-card-border px-4 py-3 text-[13.5px] last:border-0"
              >
                <span className="font-semibold text-ink-strong">
                  {r.type === 'question' ? r.target : 'Feedback'}
                </span>{' '}
                <span className="text-ink">{REASON_LABEL[r.reason] ?? r.reason}</span>{' '}
                <span className="text-muted">· {ago(r.receivedAt)}</span>
                {r.details && (
                  <p className="mt-1 max-w-[75ch] whitespace-pre-line text-card-body">
                    {r.details}
                  </p>
                )}
              </li>
            ))}
          </ul>
        </Section>
      )}

      <Section title="Recent activity">
        {events.length ? (
          <>
            <ol className="rounded-xl border border-card-border bg-surface">
              {events.map((e, i) => (
                <li
                  key={i}
                  className="flex gap-3 border-b border-card-border px-4 py-2.5 text-[13px] last:border-0"
                >
                  <time dateTime={e.at} className="w-28 shrink-0 text-muted tabular-nums">
                    {day(e.at)}{' '}
                    {new Date(e.at).toLocaleTimeString('en-US', {
                      hour: 'numeric',
                      minute: '2-digit',
                      timeZone: 'UTC',
                    })}
                  </time>
                  <span className="min-w-0 text-ink">{describe(e, catalog)}</span>
                </li>
              ))}
            </ol>
            {!allEvents && student.events.length > events.length && (
              <button
                type="button"
                onClick={() => setAllEvents(true)}
                className={cn(quietButton, 'mt-3 min-h-11 px-4 text-[13.5px] text-ink')}
              >
                Show all {student.events.length.toLocaleString()}
              </button>
            )}
          </>
        ) : (
          <Empty>No activity recorded.</Empty>
        )}
      </Section>
    </div>
  )
}

function TopicList({ topics, empty }: { topics: TopicStats[]; empty: string }) {
  if (!topics.length) return <Empty>{empty}</Empty>
  return (
    <ul className="space-y-3.5">
      {topics.map((x) => (
        <li key={x.topic}>
          <div className="flex items-baseline justify-between gap-3 text-[13.5px]">
            <span className="min-w-0 font-medium text-ink">{x.topic}</span>
            <span className="shrink-0 text-muted tabular-nums">
              {score(x.averageScore)} · {x.drills} {x.drills === 1 ? 'drill' : 'drills'} ·{' '}
              {duration(x.seconds)}
            </span>
          </div>
          <div className="mt-1.5">
            <BandBar bands={x.bands} compact className="w-full" />
          </div>
        </li>
      ))}
    </ul>
  )
}

function ConceptList({
  concepts,
  catalog,
  empty,
}: {
  concepts: Student['concepts']
  catalog: ReturnType<typeof useCatalog>
  empty: string
}) {
  if (!concepts.length) return <Empty>{empty}</Empty>
  return (
    <ul className="space-y-2 text-[13.5px]">
      {concepts.map((c) => (
        <li key={`${c.lesson}-${c.concept}`}>
          <span className="text-ink">{catalog?.conceptTitle(c.concept) ?? c.concept}</span>{' '}
          <span className="text-muted">· {catalog?.lessonTitle(c.lesson) ?? c.lesson}</span>
        </li>
      ))}
    </ul>
  )
}

// Each key point a drill missed (or only partly made), worst first, named from the question.
function missedPoints(
  questions: StudentQuestion[],
  byNumber: (n: string) => { keyPoints?: string[] } | undefined,
) {
  return questions
    .flatMap((q) =>
      q.missed.map((missed, index) => ({
        target: q.target,
        index,
        missed,
        partial: q.partial[index] ?? 0,
        drills: q.drills,
        point: byNumber(q.target)?.keyPoints?.[index] ?? `Key point ${index + 1}`,
      })),
    )
    .filter((g) => g.missed + g.partial > 0)
    .sort((a, b) => b.missed - a.missed || b.partial - a.partial || b.drills - a.drills)
}
