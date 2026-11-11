import {
  AI_SURFACE,
  BANDS,
  PAGE_LABEL,
  day,
  duration,
  score,
  studentName,
  type Summary,
} from './data'

// What the command center works out from the summary: growth against the range before, the hours
// in the owner's own time, and the exports (the whole summary as JSON with what each field means,
// the students as CSV, and a brief to paste into ChatGPT or another analysis tool).

// Change from the range before as a whole percent; null when there's nothing to compare.
export function change(now: number, before: number | undefined): number | null {
  if (before === undefined || (!now && !before)) return null
  if (!before) return Infinity
  return Math.round(((now - before) / before) * 100)
}
export const changeText = (pct: number | null) =>
  pct === null
    ? ''
    : pct === Infinity
      ? 'New'
      : `${pct > 0 ? '+' : pct < 0 ? '−' : ''}${Math.abs(pct)}%`

// The owner's offset from UTC, in whole hours, and their zone's short name ("EDT").
export function localZone(now = new Date()) {
  const name =
    new Intl.DateTimeFormat('en-US', { timeZoneName: 'short' })
      .formatToParts(now)
      .find((p) => p.type === 'timeZoneName')?.value ?? 'local time'
  return { offset: Math.round(-now.getTimezoneOffset() / 60), name }
}

export const WEEKDAYS = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
export const hourName = (h: number) => `${h % 12 || 12} ${h < 12 ? 'AM' : 'PM'}`

// Students and active time by weekday (Monday 0) and hour, moved from UTC into the owner's time.
// Older servers send no students: then a cell counts its time only.
export function localHours(cells: Summary['hours'], offset: number) {
  const students = Array.from({ length: 168 }, () => 0)
  const seconds = Array.from({ length: 168 }, () => 0)
  for (const c of cells) {
    const i = (((c.weekday * 24 + c.hour + offset) % 168) + 168) % 168
    students[i] += c.students ?? 0
    seconds[i] += c.seconds
  }
  return { students, seconds }
}

// Weeks as "Oct 20"
export const weekName = (iso: string) => day(iso)

// A text cell a spreadsheet would read as a formula (a name typed as "=HYPERLINK(...)") gets a
// leading apostrophe, so it opens as text. Numbers stay numbers.
export const csvCell = (v: unknown) => {
  let s = v === null || v === undefined ? '' : String(v)
  if (typeof v === 'string' && /^[=+\-@\t\r]/.test(s)) s = `'${s}`
  return /[",\r\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s
}
export function studentsCsv(summary: Summary) {
  const head = [
    'student_id',
    'name',
    'role',
    'device',
    'first_seen_utc',
    'last_seen_utc',
    'days_active',
    'active_minutes',
    'questions_opened',
    'drills',
    'average_score',
    'at_risk',
  ]
  const rows = summary.students.map((s) =>
    [
      s.visitor,
      s.name ?? '',
      s.role ?? '',
      s.device ?? '',
      s.firstSeen,
      s.lastSeen,
      s.days,
      Math.round(s.seconds / 60),
      s.questions,
      s.drills,
      s.averageScore ?? '',
      s.atRisk.join('; '),
    ].map(csvCell),
  )
  return [head, ...rows].map((r) => r.join(',')).join('\n') + '\n'
}

// What each part of the export means, so a reader (or a model) needs nothing else.
export const DEFINITIONS = {
  student: 'One browser: a random ID, with the name the student gave if any.',
  active: 'Any recorded use in the period: a page or question viewed, or anything below.',
  practicing:
    'Did something beyond reading: revealed an answer, drilled a question (scored by the AI), studied a concept or session, ran a mock interview, or asked the AI.',
  activeSeconds: 'Seconds with the app in view and in use, summed.',
  drill: 'A scored answer to a question, out of 10, in a band: Shaky, Almost There or Nailed It.',
  weeks: 'Monday to Sunday, UTC; the last week is the current one, so it is partial.',
  retention:
    'Students grouped by the week they first came; active[n] is how many of them were active n weeks later (active[0] is that first week).',
  audience:
    'today, week and month count students active in the last 1, 7 and 30 days; seenWeek, seenMonth and dormant split everyone ever seen by when they were last seen (under 7, 7 to 29, 30 or more days ago).',
  hours: 'Students active and active seconds by weekday (0 = Monday) and hour, UTC.',
  learning:
    "Per question, from each student's first drill on it in the range: first score, share of key points hit, tries to reach Nailed It, and discrimination (how well a first try tracks the same student's other first tries, from -1 to 1).",
  atRisk:
    'Plain reasons a returning student may be slipping: away 7+ days, rarely active, or scores falling.',
}

export function exportJson(summary: Summary) {
  return (
    JSON.stringify(
      {
        product: 'Wall Street Prep Interview Prep',
        exportedAt: new Date().toISOString(),
        definitions: DEFINITIONS,
        summary,
      },
      null,
      2,
    ) + '\n'
  )
}

// A plain-text brief of the period, in Markdown, ready to paste into ChatGPT with a question.
export function chatBrief(
  summary: Summary,
  topicRows: { topic: string; averageScore: number | null; drills: number }[],
) {
  const t = summary.totals
  const p = summary.previous
  const pct = (now: number, before?: number) => {
    const c = changeText(change(now, before))
    return before === undefined
      ? ''
      : ` (previous ${summary.days} days: ${before.toLocaleString()}${c ? `, ${c}` : ''})`
  }
  const lines = [
    `# Wall Street Prep Interview Prep: usage over the last ${summary.days} days`,
    `Since ${day(summary.since)} (UTC)${summary.role ? `, ${summary.role} students only` : ', all roles'}. Definitions are at the end.`,
    '',
    '## Headline',
    `- Practicing students: ${(t.practicing ?? 0).toLocaleString()}${pct(t.practicing ?? 0, p?.practicing)}`,
    `- Active students: ${t.students.toLocaleString()}${pct(t.students, p?.students)}`,
    `- New students: ${t.newStudents.toLocaleString()}${pct(t.newStudents, p?.newStudents)}`,
    `- Came back on another day: ${t.returning.toLocaleString()} of ${t.students.toLocaleString()}`,
    `- Drills scored: ${t.drills.toLocaleString()}${pct(t.drills, p?.drills)}; average score ${score(t.averageScore)}`,
    `- AI turns: ${t.aiMessages.toLocaleString()}${pct(t.aiMessages, p?.aiMessages)}`,
    `- Mock interviews finished: ${t.mocks.toLocaleString()}${pct(t.mocks, p?.mocks)}`,
    `- Active time: ${duration(t.activeSeconds)}${p ? ` (previous: ${duration(p.activeSeconds)})` : ''}`,
  ]
  const a = summary.audience
  if (a)
    lines.push(
      '',
      '## Audience now',
      `- Active today ${a.today}, last 7 days ${a.week}, last 30 days ${a.month}; practicing in the last 7 days ${a.practicingWeek}`,
      `- Daily over monthly active: ${a.month ? Math.round((a.averageDaily / a.month) * 100) : 0}%`,
      `- Everyone ever seen: ${a.everyone}; last seen this week ${a.seenWeek}, earlier this month ${a.seenMonth}, 30+ days ago ${a.dormant}`,
    )
  if (summary.weekly?.length)
    lines.push(
      '',
      '## Weekly (week of, Monday UTC; the last is partial)',
      '| Week of | Active | Practicing | New | Returning | Drills | AI turns | Active time |',
      '|---|---|---|---|---|---|---|---|',
      ...summary.weekly.map(
        (w) =>
          `| ${weekName(w.week)} | ${w.students} | ${w.practicing} | ${w.new} | ${w.returning} | ${w.drills} | ${w.ai} | ${duration(w.seconds)} |`,
      ),
    )
  if (summary.retention?.length)
    lines.push(
      '',
      '## Retention by first week (share active n weeks later)',
      ...summary.retention.map(
        (c) =>
          `- ${weekName(c.week)}, ${c.students} students: ${c.active
            .map((n, i) => `wk${i} ${c.students ? Math.round((n / c.students) * 100) : 0}%`)
            .join(', ')}`,
      ),
    )
  lines.push(
    '',
    '## How far students got (of active students)',
    ...summary.journey.map((j) => `- ${j.step}: ${j.students}`),
    '',
    '## Where the time goes',
    ...summary.pages
      .slice(0, 10)
      .map(
        (pg) =>
          `- ${PAGE_LABEL[pg.page] ?? pg.page}: ${duration(pg.seconds)}, ${pg.students} students`,
      ),
  )
  if (summary.ai?.length)
    lines.push(
      '',
      '## AI turns by place',
      ...summary.ai.map((x) => `- ${AI_SURFACE[x.surface] ?? x.surface}: ${x.turns}`),
    )
  lines.push(
    '',
    '## Drill results',
    ...BANDS.map((b) => `- ${b.band}: ${summary.bands[b.band]}`),
    '',
    '## Topics, lowest average score first',
    ...topicRows
      .slice(0, 12)
      .map((x) => `- ${x.topic}: ${score(x.averageScore)} over ${x.drills} drills`),
    '',
    '## Hardest questions (lowest first try, 3 or more students)',
    ...summary.questions
      .filter(
        (q) => q.learning && q.learning.firstScore.value !== null && q.learning.firstScore.n >= 3,
      )
      .sort((x, y) => x.learning!.firstScore.value! - y.learning!.firstScore.value!)
      .slice(0, 10)
      .map(
        (q) =>
          `- ${q.target}: first try ${score(q.learning!.firstScore.value)}, n = ${q.learning!.firstScore.n}`,
      ),
  )
  const risky = summary.students.filter((s) => s.atRisk.length)
  lines.push(
    '',
    `## Students at risk: ${risky.length}`,
    ...risky.slice(0, 15).map((s) => `- ${studentName(s.visitor, s.name)}: ${s.atRisk.join('; ')}`),
    '',
    `## Reports and feedback in the period: ${summary.reports.filter((r) => r.receivedAt.slice(0, 10) >= summary.since).length}`,
    '',
    '## Definitions',
    ...Object.entries(DEFINITIONS).map(([k, v]) => `- ${k}: ${v}`),
  )
  return lines.join('\n') + '\n'
}

export function download(name: string, text: string, type: string) {
  const url = URL.createObjectURL(new Blob([text], { type }))
  const a = document.createElement('a')
  a.href = url
  a.download = name
  // Attached while clicked and revoked later: Safari and some Firefox builds lose the file otherwise
  document.body.appendChild(a)
  a.click()
  a.remove()
  setTimeout(() => URL.revokeObjectURL(url), 1000)
}
