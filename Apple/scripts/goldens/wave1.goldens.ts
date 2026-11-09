import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { format, resolveConfig } from 'prettier'
import { afterEach, test, vi } from 'vitest'
import * as AI from '@/data/aiReplies'
import {
  CHAPTERS,
  CHAPTER_SHORT,
  CURRICULA,
  ROLES,
  chaptersFor,
  priorityFor,
} from '@/data/curriculum'
import * as Drill from '@/data/drill'
import {
  PLAN_MOCKS,
  PLAN_STAGES,
  WEEKLY_GOALS,
  checkPlan,
  checkRequest,
  weekQuestions,
  weeksUntil,
  type PlanRequest,
} from '@/data/planSchema'
import type { Question } from '@/data/questionMeta'
import { TOPIC_QUESTIONS, questionById } from '@/data/questions'
import * as Sessions from '@/data/sessions'
import { conceptItem, syllabusFor } from '@/data/syllabus'
import { MAX_BANK, daysUntil, interviewLine } from '@/lib/goals'
import { NAME_MAX, cleanName, graphemes } from '@/lib/learner'
import * as Lbo from '@/lib/paperLbo'
import { initials, profileName } from '@/lib/student'
import { midSentence, relativeDay } from '@/lib/utils'
import files from 'virtual:wsp-data/concepts'

// Real outputs of the web's wave 1 logic (sessions, curriculum, student, planSchema, syllabus,
// drill, paperLbo, utils, goals, learner, aiReplies) for the native golden tests
// (Apple/Tests/*GoldenTests.swift). Inputs are the bundled bank and curriculum, every role and edge
// strings, sampled to keep the files small. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/wave1.vitest.config.ts
// Written as the repo's Prettier formats it, so `prettier --check .` passes.
const out = async (name: string, data: unknown) => {
  const filepath = fileURLToPath(new URL(name, import.meta.url))
  const options = await resolveConfig(filepath)
  writeFileSync(filepath, await format(JSON.stringify(data), { ...options, filepath }))
}

// FNV-1a over UTF-16 code units, so a long text is checked without storing it.
const fnv = (s: string) => {
  let h = 2166136261
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619) >>> 0
  return h
}

const bank = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
const every = <T>(xs: readonly T[], n: number) => xs.filter((_, i) => i % n === 0)
const lessons = CHAPTERS.flatMap((c) =>
  CURRICULA[c].flatMap((s) => s.lessons.map((lesson) => ({ chapter: c, section: s, lesson }))),
)

// Time zones the tests may run in. The Swift test compares the block for its own zone.
const ZONES = [
  'UTC',
  'GMT',
  'America/New_York',
  'America/Chicago',
  'America/Denver',
  'America/Los_Angeles',
  'America/Santiago',
  'America/Sao_Paulo',
  'Europe/London',
  'Europe/Madrid',
  'Europe/Berlin',
  'Asia/Kolkata',
  'Asia/Kathmandu',
  'Asia/Shanghai',
  'Asia/Tokyo',
  'Australia/Sydney',
  'Pacific/Auckland',
]
const zoned = <T>(f: () => T) =>
  Object.fromEntries(
    ZONES.map((tz) => {
      process.env.TZ = tz
      return [tz, f()]
    }),
  )
afterEach(() => {
  delete process.env.TZ
  vi.useRealTimers()
  vi.unstubAllGlobals()
})

// Strings that probe JavaScript's string rules: white space, case, surrogates, combining marks.
const EDGE = [
  '',
  ' ',
  '\t\n',
  '\u00a0x\u00a0',
  '\ufeffx\ufeff',
  '\u0085x\u0085',
  '\u2028x\u3000',
  'a  b',
  'Mary Ann Lee',
  ' mary   ann ',
  'élodie',
  'ßtraße',
  'ǆemal',
  'İstanbul',
  '\u{1F600} smile',
  '\u{10428}x',
  'e\u0301cole',
  'ΣΑΣ ΟΔΟΣ',
  '👨\u200d👩\u200d👧 family',
  '🇨🇱🇺🇸',
  'x\r\ny',
  '한국어',
  'नमस्ते',
  'DCF strengths',
  'Free cash flow',
  'EV/EBITDA multiple',
  'M&A Accretion',
  'iPhone XR',
  'A',
  'aB',
  'ÀB',
  'ÉCOLE Normale',
]

test('sessions and curriculum goldens', async () => {
  const titles = lessons.map((l) => l.lesson.title)
  const queries = [
    '',
    '   ',
    'EBITDA',
    '  ebitda  ',
    'Equity Value',
    'taxes',
    'deferred tax',
    'DCF',
    'Accretion',
    'xyzzy',
    'ETFs',
    'Équity',
    'lbo',
    'WACC',
    'brainteaser',
    ...every(titles, 9).map((t) => t.split(' ').slice(-1)[0]),
    ...every(lessons, 13).map((l) => l.section.title),
    ...every(lessons, 17).map((l) => l.lesson.intro.slice(10, 30)),
  ]
  const topics = [
    '  why is EBITDA used???  ',
    'what is a DCF.',
    'hello?!.',
    '?',
    'ß test',
    '\u{10428}x',
    'é',
    'how do deferred taxes work with depreciation?',
    'Walk me through an LBO',
    'equity value vs enterprise value',
    'merger accretion dilution analysis',
    'x'.repeat(66) + '   yyyyyy',
    'a'.repeat(80),
    'word '.repeat(20),
    'a'.repeat(65) + '\u{1F600}bbbb',
    'nothing matches qqqq',
    ...EDGE,
  ]
  await out('wave1-sessions.json', {
    matchingLessons: queries.map((query) => ({
      query,
      ids: Sessions.matchingLessons(query).map((l) => l.id),
    })),
    findLesson: [...lessons.map((l) => l.lesson.id), 'nope', ''].map((id) => {
      const f = Sessions.findLesson(id)
      return { id, found: f && { chapter: f.chapter, section: f.section.id } }
    }),
    openLesson: [...every(lessons, 4).map((l) => l.lesson.id), 'acc-fsa-1', 'nope'].map(
      (lessonId) => {
        const o = Sessions.openSession({ kind: 'lesson', lessonId })
        return { lessonId, title: o.title, messages: o.messages.map((m) => [m.from, m.text]) }
      },
    ),
  })
  await out('wave1-curriculum.json', {
    chapters: CHAPTERS.map((c) => ({
      name: c,
      short: CHAPTER_SHORT[c],
      sections: CURRICULA[c].map((s) => s.id),
    })),
    roles: ROLES.map((role) => ({
      role,
      order: chaptersFor(role),
      priorities: CHAPTERS.map((c) => priorityFor(role, c)),
    })),
  })
})

test('student goldens', async () => {
  // student.ts keeps these two private: its `joinedAt` pattern and the STUDENT_JOINED expression.
  const DAY = /^\d{4}-\d{2}-\d{2}$/
  const joinedMonth = (day: string) => {
    const [y, m] = day.split('-').map(Number)
    return new Date(y, m - 1).toLocaleDateString('en-US', { month: 'short', year: 'numeric' })
  }
  const days = [
    '2026-10-14',
    '2026-01-01',
    '2026-12-31',
    '2026-13-01',
    '2026-00-01',
    '2026-99-01',
    '0099-05-01',
    '0000-01-01',
    '0100-02-01',
    '1999-12-31',
    '2000-02-29',
    '9999-12-01',
  ]
  const notDays = [
    '',
    '2026-1-01',
    '2026/10/14',
    '2026-10-14 ',
    '２０２６-10-14',
    '2026-10-1x',
    'abcd-ef-gh',
  ]
  await out('wave1-student.json', {
    profileName: ['', 'Mary Ann'].map((name) => [name, profileName(name)]),
    initials: [...EDGE, 'mary', 'a b c', ' x  y ', 'ǆ ǆ', 'ß x'].map((name) => [
      name,
      initials(name),
    ]),
    isDay: [...days, ...notDays].map((d) => [d, DAY.test(d)]),
    joinedMonth: zoned(() => days.map((d) => [d, joinedMonth(d)])),
  })
})

test('plan schema goldens', async () => {
  const sample = every(bank, 70).slice(0, 30)
  const base: PlanRequest = {
    role: 'Investment Banking',
    today: '2026-10-15',
    interviewDate: '2026-11-20',
    bank: 'Goldman Sachs',
    weeklyGoal: 10,
    topics: CHAPTERS.slice(0, 4).map((topic, i) => ({
      topic,
      right: i,
      partly: 1,
      wrong: 2 - (i % 2),
      stopped: i === 3,
    })),
    questions: sample.map((x, i) => ({
      number: x.number,
      topic: CHAPTERS[i % CHAPTERS.length],
      // Mostly core and depth, a few Your Story (story) and Behavioral Stories (stories)
      stage: i % 11 === 0 ? 'story' : i % 13 === 0 ? 'stories' : i % 3 === 0 ? 'depth' : 'core',
      difficulty: x.difficulty,
      test: i % 5 === 0 ? 'wrong' : null,
      score: i % 4 === 0 ? i % 11 : null,
    })),
    mocks: [...PLAN_MOCKS],
    sessions: every(lessons, 10).map((l) => ({
      id: l.lesson.id,
      title: l.lesson.title,
      topic: l.chapter,
      weak: ['Concept one', 'Concept two'],
    })),
  }
  const r = (patch: (x: PlanRequest) => void) => {
    const x = structuredClone(base)
    patch(x)
    return x
  }
  // Type-correct requests only: Swift builds them as PlanRequest, so missing or extra keys and
  // values of the wrong type can't reach it.
  const requests: [string, PlanRequest][] = [
    ['base', base],
    ['same day', r((x) => (x.interviewDate = x.today))],
    ['before today', r((x) => (x.interviewDate = '2026-10-14'))],
    ['730 days', r((x) => (x.interviewDate = '2028-10-14'))],
    ['731 days', r((x) => (x.interviewDate = '2028-10-15'))],
    ['unpadded date', r((x) => (x.today = '2026-1-05'))],
    ['Feb 30 rolls', r((x) => (x.interviewDate = '2026-02-30'))],
    ['month 13 rolls', r((x) => (x.interviewDate = '2026-13-01'))],
    ['two-digit year', r((x) => ((x.today = '0099-01-01'), (x.interviewDate = '1999-06-01')))],
    ['bank empty', r((x) => (x.bank = ''))],
    ['bank untrimmed', r((x) => (x.bank = ' Goldman'))],
    ['bank NBSP', r((x) => (x.bank = 'Goldman\u00a0'))],
    ['bank 60', r((x) => (x.bank = 'b'.repeat(60)))],
    ['bank 61', r((x) => (x.bank = 'b'.repeat(61)))],
    ['bank 30 emoji', r((x) => (x.bank = '\u{1F600}'.repeat(30)))],
    ['bank 31 emoji', r((x) => (x.bank = '\u{1F600}'.repeat(31)))],
    ['role empty', r((x) => (x.role = ''))],
    ['role 61', r((x) => (x.role = 'r'.repeat(61)))],
    ['role feff', r((x) => (x.role = '\ufeffIB'))],
    ['role nel', r((x) => (x.role = 'IB\u0085'))],
    ['goal 15', r((x) => (x.weeklyGoal = 15))],
    ['goal 50', r((x) => (x.weeklyGoal = 50))],
    ['13 topics', r((x) => (x.topics = Array(13).fill(x.topics[0])))],
    ['count 101', r((x) => (x.topics[0].right = 101))],
    ['count 100', r((x) => (x.topics[0].wrong = 100))],
    ['count negative', r((x) => (x.topics[0].partly = -1))],
    ['score 11', r((x) => (x.questions[0].score = 11))],
    ['score 10', r((x) => (x.questions[0].score = 10))],
    ['score 0', r((x) => (x.questions[0].score = 0))],
    ['test right', r((x) => (x.questions[1].test = 'right'))],
    ['lower number', r((x) => (x.questions[0].number = 'acc-12'))],
    ['5 digits', r((x) => (x.questions[0].number = 'ACC-12345'))],
    ['4 digits', r((x) => (x.questions[0].number = 'ACC-1234'))],
    ['no letters', r((x) => (x.questions[0].number = '-12'))],
    ['two dashes', r((x) => (x.questions[0].number = 'AC-C-12'))],
    ['session caps', r((x) => (x.sessions[0].id = 'Acc-1'))],
    ['session 4 digits', r((x) => (x.sessions[0].id = 'a-b-1234'))],
    ['session no words', r((x) => (x.sessions[0].id = '1'))],
    ['session digit word', r((x) => (x.sessions[0].id = 'fm-3s-2'))],
    ['session number words', r((x) => (x.sessions[0].id = '12-3'))],
    ['session lone dash digit', r((x) => (x.sessions[0].id = '-3'))],
    ['session double dash', r((x) => (x.sessions[0].id = 'a--b-1'))],
    ['session trailing dash', r((x) => (x.sessions[0].id = 'ab-1-'))],
    ['21 weak', r((x) => (x.sessions[0].weak = Array(21).fill('w')))],
    ['empty weak item', r((x) => (x.sessions[0].weak = ['']))],
    ['title 121', r((x) => (x.sessions[0].title = 't'.repeat(121)))],
    ['no questions', r((x) => (x.questions = []))],
  ]
  const ids = (n: number, from = 0) => base.questions.slice(from, from + n).map((q) => q.number)
  // Your Story first (weeks 1 and 2 only), then core and missed questions, then the rest.
  const story = base.questions.filter((q) => q.stage === 'story').map((q) => q.number)
  const first = base.questions
    .filter((q) => q.stage !== 'story' && (q.stage === 'core' || q.test))
    .map((q) => q.number)
  const later = base.questions
    .filter((q) => q.stage !== 'story' && !(q.stage === 'core' || q.test))
    .map((q) => q.number)
  const week = (
    questions: string[],
    sessions: string[] = [],
    focus = 'Core topics',
    mocks: string[] = [],
  ) => ({ focus, sessions, questions, mocks })
  const n = weeksUntil(base.today, base.interviewDate)
  const weeks = (fill: (i: number) => ReturnType<typeof week>) =>
    Array.from({ length: n }, (_, i) => fill(i))
  const ordered = [...story, ...first, ...later]
  const cap = weekQuestions(base.weeklyGoal)
  const good = {
    summary: 'A plan.',
    weeks: weeks((i) =>
      week(
        ordered.slice(i * 5, i * 5 + 5),
        i === 0 ? [base.sessions[0].id] : [],
        'Core topics',
        // The final round in the last week; the other two after the questions they follow
        i === n - 1 ? ['behavioral', 'technical', 'final'] : [],
      ),
    ),
  }
  const plans: [string, unknown][] = [
    ['good', good],
    ['null', null],
    ['array', []],
    ['string', 'plan'],
    ['no weeks', { summary: 'A plan.', weeks: [] }],
    ['extra key', { ...good, extra: 1 }],
    ['missing summary', { weeks: good.weeks }],
    ['summary untrimmed', { ...good, summary: ' A plan.' }],
    ['summary 400', { ...good, summary: 's'.repeat(400) }],
    ['summary 401', { ...good, summary: 's'.repeat(401) }],
    ['summary empty', { ...good, summary: '' }],
    ['one week short', { ...good, weeks: good.weeks.slice(1) }],
    ['one week more', { ...good, weeks: [...good.weeks, week([])] }],
    ['13 weeks', { ...good, weeks: Array(13).fill(week([])) }],
    ['focus 80', { ...good, weeks: good.weeks.map((w) => ({ ...w, focus: 'f'.repeat(80) })) }],
    ['focus 81', { ...good, weeks: good.weeks.map((w) => ({ ...w, focus: 'f'.repeat(81) })) }],
    ['week extra key', { ...good, weeks: good.weeks.map((w) => ({ ...w, note: '' })) }],
    ['number id', { ...good, weeks: [week([1 as never]), ...good.weeks.slice(1)] }],
    ['unknown id', { ...good, weeks: [week(['ZZZ-1']), ...good.weeks.slice(1)] }],
    [
      'session as question',
      { ...good, weeks: [week([base.sessions[0].id]), ...good.weeks.slice(1)] },
    ],
    ['question as session', { ...good, weeks: [week([], [ids(1)[0]]), ...good.weeks.slice(1)] }],
    ['duplicate', { ...good, weeks: [week([ordered[0], ordered[0]]), ...good.weeks.slice(1)] }],
    ['duplicate across weeks', { ...good, weeks: weeks(() => week([ordered[0]])) }],
    [
      'goal plus one in a week',
      { ...good, weeks: [week(ordered.slice(0, cap + 1)), ...weeks(() => week([])).slice(1)] },
    ],
    [
      'goal less 2 in a week',
      { ...good, weeks: [week(ordered.slice(0, cap)), ...weeks(() => week([])).slice(1)] },
    ],
    [
      'three sessions in a week',
      {
        ...good,
        weeks: [
          week([], base.sessions.slice(0, 3).map((x) => x.id)),
          ...weeks(() => week([])).slice(1),
        ],
      },
    ],
    [
      'depth first',
      { ...good, weeks: weeks((i) => week(i === 0 ? [later[0]] : i === 1 ? [first[0]] : [])) },
    ],
    [
      'same week mixed',
      { ...good, weeks: weeks((i) => week(i === 0 ? [later[0], first[0]] : [])) },
    ],
    [
      'story in week 2',
      { ...good, weeks: weeks((i) => week(i === 0 ? [first[0]] : i === 1 ? [story[1]] : [])) },
    ],
    [
      'story in week 3',
      { ...good, weeks: weeks((i) => week(i === 0 ? [first[0]] : i === 2 ? [story[1]] : [])) },
    ],
    ['mocks missing', { ...good, weeks: good.weeks.map(({ mocks: _, ...w }) => w) }],
    ['unknown mock', { ...good, weeks: weeks((i) => week([], [], 'x', i === 0 ? ['oral'] : [])) }],
    [
      'duplicate mock',
      { ...good, weeks: weeks((i) => week([], [], 'x', i < 2 ? ['technical'] : [])) },
    ],
    [
      'final before the last week',
      { ...good, weeks: weeks((i) => week([], [], 'x', i === 0 ? ['final'] : [])) },
    ],
    [
      'technical mock before the last core question',
      {
        ...good,
        weeks: weeks((i) =>
          week(i === 0 ? [first[0]] : i === 1 ? [first.find((x) => x !== first[0])!] : [], [], 'x', i === 0 ? ['technical'] : []),
        ),
      },
    ],
    [
      'mock only',
      { ...good, weeks: weeks((i) => week([], [], 'x', i === n - 1 ? ['final'] : [])) },
    ],
    ['nothing to do', { ...good, weeks: weeks(() => week([])) }],
    ['sessions only', { ...good, weeks: weeks((i) => week([], i ? [] : [base.sessions[1].id])) }],
  ]
  const datePairs = [
    ['2026-10-15', '2026-10-15'],
    ['2026-10-15', '2026-10-16'],
    ['2026-10-15', '2026-10-22'],
    ['2026-10-15', '2026-10-23'],
    ['2026-10-15', '2027-01-07'],
    ['2026-10-15', '2027-01-08'],
    ['2026-10-15', '2028-10-14'],
    ['2026-10-15', '2026-10-01'],
    ['2026-02-28', '2026-03-01'],
    ['2028-02-28', '2028-03-07'],
    ['2026-12-31', '2027-01-01'],
    ['2026-13-01', '2027-01-01'],
    ['2026-00-31', '2025-12-31'],
    ['2026-02-30', '2026-03-02'],
    ['0050-01-01', '1950-01-08'],
    ['0099-12-25', '2000-01-01'],
    ['2026-10-00', '2026-10-30'],
    ['2026-10-15', '2026-10-99'],
  ]
  await out('wave1-planschema.json', {
    WEEKLY_GOALS,
    PLAN_STAGES,
    PLAN_MOCKS,
    weeksUntil: datePairs.map(([a, b]) => [a, b, weeksUntil(a, b)]),
    request: base,
    // Each request as the fields it changes in `request`.
    requests: requests.map(([name, req]) => ({
      name,
      patch: Object.fromEntries(
        Object.entries(req).filter(
          ([k, v]) => JSON.stringify(v) !== JSON.stringify(base[k as keyof PlanRequest]),
        ),
      ),
      ok: checkRequest(req) !== null,
    })),
    plans: plans.map(([name, plan]) => ({ name, plan, ok: checkPlan(plan, base) !== null })),
    // The rule check at the edges of the week count: 1 and 12 weeks.
    edgeWeeks: [
      ['2026-10-15', '2026-10-15'],
      ['2026-10-15', '2027-10-15'],
    ].map(([today, interviewDate]) => {
      const req = { ...base, today, interviewDate }
      const count = weeksUntil(today, interviewDate)
      const plan = {
        summary: 'A plan.',
        weeks: Array.from({ length: count }, (_, i) => week(i ? [] : [first[0]])),
      }
      return { today, interviewDate, plan, ok: checkPlan(plan, req) !== null }
    }),
  })
})

test('syllabus goldens', async () => {
  const taught = new Map<string, number>()
  for (const l of lessons)
    for (const item of syllabusFor(l.lesson.id)) taught.set(item.id, (taught.get(item.id) ?? 0) + 1)
  const conceptIds = Object.values(files).flatMap((f) => f.concepts.map((c) => c.id))
  const probe = [
    ...conceptIds.filter((id) => (taught.get(id) ?? 0) > 1),
    ...every(
      conceptIds.filter((id) => (taught.get(id) ?? 0) <= 1),
      12,
    ),
    'no-such-concept',
    '',
  ]
  await out('wave1-syllabus.json', {
    syllabi: [...lessons.map((l) => l.lesson.id), 'nope'].map((id) => {
      const items = syllabusFor(id)
      return {
        id,
        concepts: items.map((i) => i.id),
        titles: fnv(items.map((i) => i.title ?? '').join('\n')),
        goals: fnv(items.map((i) => i.goal).join('\n')),
      }
    }),
    conceptItem: probe.map((id) => {
      const item = conceptItem(id)
      return { id, item: item && { id: item.id, title: item.title, goal: fnv(item.goal) } }
    }),
  })
})

test('drill goldens', async () => {
  const sample = every(bank, 45)
  // Answers and chat lines are bank text, stored as where they come from: `{ a: id, units }` is the
  // first `units` UTF-16 units of that question's answer (all of it without `units`), `{ q: id }`
  // its question. Scores and coach turns keep their results and a hash of each text.
  type Source = string | { a: string; units?: number } | { q: string }
  const text = (s: Source) =>
    typeof s === 'string'
      ? s
      : 'q' in s
        ? questionById(s.q)!.q
        : questionById(s.a)!.a.slice(0, s.units ?? Infinity)
  const answers = (x: Question, i: number): Source[] => [
    { a: x.id },
    { a: bank[(i * 37 + 11) % bank.length].id },
    (x.keyPoints ?? []).slice(0, 1).join(' '),
    (x.keyPoints ?? []).slice(1).join('. '),
    { a: x.id, units: Math.floor(x.a.length / 3) },
    '',
    "I don't know",
  ]
  const chats = (x: Question, i: number): Source[] => [
    `What about ${(x.keyPoints?.[0] ?? '').split(' ').slice(0, 4).join(' ')}?`,
    { q: x.id },
    x.variants?.[0] ?? x.q,
    'What should I eat for dinner tonight?',
    '',
    { q: bank[(i * 53 + 7) % bank.length].id },
  ]
  const brief = (s: Drill.DrillScore) => ({
    results: s.points.map((p) => p.result),
    watchOut: s.watchOut === undefined ? null : fnv(s.watchOut),
    verdict: s.verdict,
  })
  const questions = sample.map((x, i) => {
    const scores = answers(x, i).map((answer) => ({
      answer,
      score: Drill.scoreAnswer(x, text(answer)),
    }))
    const score = scores[2].score
    return {
      id: x.id,
      keywords: (x.keyPoints ?? []).map(Drill.keywordsOf),
      watchOut: (x.keyPoints ?? []).map(Drill.isWatchOut),
      explain: fnv(Drill.explainFromKeyPoints(x)),
      scores: scores.map((s) => ({ answer: s.answer, score: brief(s.score) })),
      // Turn j replies to score 0 when j is odd, else score 2, and has drifted once when j % 3 is 2.
      chats: chats(x, i).map((chat, j) => {
        const turn = Drill.coachTurn(
          x,
          j % 2 ? scores[0].score : score,
          text(chat),
          j % 3 === 2 ? 1 : 0,
        )
        return {
          text: chat,
          relevance: Drill.relevance(x, text(chat)),
          turn: { kind: turn.kind, text: fnv(turn.text) },
        }
      }),
    }
  })
  const texts = [
    ...EDGE,
    "I don't know",
    'i really dont know',
    'I do not know',
    'idk',
    'IDK lol',
    'no idea',
    'not sure',
    'no clue',
    'pass',
    'Pass.',
    'skip',
    "I'm stuck",
    'im stuck',
    'stuck',
    'unstuck',
    'passing grade',
    'I dunno know',
    'i\u00a0dont\u00a0know',
    'I don’t know',
    "I don't know but I think revenue minus costs gives you net income here",
    'one two three four five six seven eight idk',
    'one two three four five six seven idk',
    'again',
    'try again',
    'Retry please',
    'redo',
    'one more',
    'another go',
    'gains',
    'againx',
    'one  more',
    'RÉdo',
    'again_',
    'éagain',
    'Watch out: x',
    'watch OUT:  x',
    'Watch out x',
    'Watch out :x',
  ]
  const results = ['hit', 'partial', 'missed'] as const
  const lists: Drill.PointResult[][] = [[]]
  for (let len = 1; len <= 4; len++)
    for (let k = 0; k < 3 ** len; k++)
      lists.push(Array.from({ length: len }, (_, j) => results[Math.floor(k / 3 ** j) % 3]))
  const withPoints = bank.filter((x) => (x.keyPoints ?? []).some(Drill.isWatchOut)).slice(0, 3)
  await out('wave1-drill.json', {
    RETRY_COACHING: Drill.RETRY_COACHING,
    WHOLE_ANSWER: Drill.WHOLE_ANSWER,
    questions,
    texts: texts.map((text) => ({
      text,
      stuck: Drill.isStuck(text),
      retry: Drill.wantsRetry(text),
      watchOut: Drill.isWatchOut(text),
      keywords: Drill.keywordsOf(text),
      quality: Drill.qualityOf(Drill.scoreAnswer({ keyPoints: [] }, text), text),
    })),
    verdicts: lists.map((r) => [r, Drill.verdictOf(r.map((result) => ({ result })))]),
    fromAI: withPoints.flatMap((x) => {
      const must = (x.keyPoints ?? []).filter((p) => !Drill.isWatchOut(p)).length
      const pick = (n: number) => Array.from({ length: n }, (_, i) => results[i % 3])
      return [
        { results: pick(must), notes: pick(must).map((r) => `note ${r}`), trap: true },
        { results: pick(must), notes: ['only one'], trap: false, takeaway: '', missed: [] },
        { results: pick(must), notes: [], trap: false, takeaway: 'Say X.', missed: ['X'] },
        { results: pick(must + 1), notes: [], trap: false },
      ].map((ai) => ({
        id: x.id,
        ai,
        score: Drill.scoreFromAI(x, {
          results: ai.results,
          notes: ai.notes,
          fell_into_trap: ai.trap,
          takeaway: ai.takeaway,
          missed: ai.missed,
        }),
      }))
    }),
  })
})

test('paper LBO goldens', async () => {
  const seeds = [
    ...Array.from({ length: 60 }, (_, i) => i + 1),
    0,
    42,
    4821,
    65535,
    65536,
    2147483647,
    2147483648,
    4294967295,
    4294967296,
    999999999,
  ]
  const ids = [
    ...seeds.flatMap((s) => [`foundation-${s}`, `advanced-${s}`]),
    ...Lbo.LBO_CASES.map((c) => c.id),
    'advanced-0042',
    'foundation-000000001',
    'advanced-1234567890',
    'advanced-',
    'Advanced-5',
    'advanced-5 ',
    'advanced-５',
    'standard-1',
    'nope',
    '',
  ]
  const cases = ids.map((id) => ({ id, level: Lbo.levelOf(id), case: Lbo.caseFor(id) }))
  const made = cases.flatMap((c) => (c.case ? [c.case] : []))
  const estimates = [
    '2.1',
    '2.1x',
    '2.1X',
    '2.1 x',
    '2.1×',
    ' 2.1 ',
    '15',
    '15%',
    '15 %',
    '.5',
    '5.',
    '.',
    '',
    'x',
    '%',
    '+2',
    '++2',
    '-2',
    '-15%',
    '-100',
    '-100.5',
    '+-1',
    '1e2',
    '0x10',
    '1,5',
    '1.2.3',
    '２',
    '\u00a03\u00a0',
    '3\ufeff',
    '9'.repeat(400),
    '00012.50',
    '-0',
    'Infinity',
    'NaN',
    '2.5xx',
    'x2',
  ]
  const drafts = [
    null,
    '',
    'null',
    '[]',
    '5',
    'not json',
    JSON.stringify(Lbo.newDraft()),
    JSON.stringify({ ...Lbo.newDraft('advanced-42'), moicInput: '2.1', status: 'checked' }),
    JSON.stringify({ ...Lbo.newDraft('foundation-7'), irrInput: '15%', status: 'revealed' }),
    JSON.stringify({ ...Lbo.newDraft(), schemaVersion: 2 }),
    JSON.stringify({ ...Lbo.newDraft(), schemaVersion: '1' }),
    JSON.stringify({ ...Lbo.newDraft(), schemaVersion: true }),
    JSON.stringify({ ...Lbo.newDraft(), caseId: 'nope' }),
    JSON.stringify({ ...Lbo.newDraft(), caseId: 7 }),
    JSON.stringify({ ...Lbo.newDraft(), moicInput: 'm'.repeat(80) }),
    JSON.stringify({ ...Lbo.newDraft(), moicInput: 'm'.repeat(81) }),
    JSON.stringify({ ...Lbo.newDraft(), irrInput: '\u{1F600}'.repeat(40) }),
    JSON.stringify({ ...Lbo.newDraft(), irrInput: '\u{1F600}'.repeat(41) }),
    JSON.stringify({ ...Lbo.newDraft(), moicInput: 2 }),
    JSON.stringify({ ...Lbo.newDraft(), status: 'done' }),
    JSON.stringify({ ...Lbo.newDraft(), status: null }),
    JSON.stringify({ ...Lbo.newDraft(), caseRevision: 9, answerLocale: 'fr', extra: true }),
    JSON.stringify({ schemaVersion: 1, caseId: 'baseline', moicInput: '', irrInput: '' }),
    JSON.stringify({
      schemaVersion: 1.0,
      caseId: 'baseline',
      moicInput: '',
      irrInput: '',
      status: 'draft',
    }),
  ]
  await out('wave1-paperlbo.json', {
    LBO_KEY: Lbo.LBO_KEY,
    newDraft: Lbo.newDraft(),
    cases,
    results: [...Lbo.LBO_CASES, ...made.slice(0, 40)].map((c) => ({
      id: c.id,
      result: Lbo.calculateLbo(c),
    })),
    corners: [
      { ...Lbo.LBO_CASES[0], repaymentPercent: -1 },
      { ...Lbo.LBO_CASES[0], repaymentPercent: 101 },
      { ...Lbo.LBO_CASES[0], exitMultiple: 0 },
      { ...Lbo.LBO_CASES[0], debtPercent: 100 },
      { ...Lbo.LBO_CASES[0], debtPercent: 120 },
      { ...Lbo.LBO_CASES[0], exitMultiple: 2, debtPercent: 90 },
    ].map((c) => ({ case: c, result: Lbo.calculateLbo(c) })),
    sensitivity: [
      ...Lbo.LBO_CASES,
      ...made.filter((c) => c.repaymentPercent <= 10 || c.repaymentPercent >= 90).slice(0, 4),
      { ...Lbo.LBO_CASES[0], repaymentPercent: 5 },
      { ...Lbo.LBO_CASES[0], repaymentPercent: 95 },
      { ...Lbo.LBO_CASES[0], repaymentPercent: 10 },
      { ...Lbo.LBO_CASES[0], repaymentPercent: 90 },
      { ...Lbo.LBO_CASES[0], exitMultiple: 1, debtPercent: 95 },
    ].map((c) => ({ case: c, sensitivity: Lbo.lboSensitivity(c) })),
    estimates: estimates.map((raw) => ({
      raw,
      moic: Lbo.parseEstimate(raw, 'moic'),
      irr: Lbo.parseEstimate(raw, 'irr'),
    })),
    grades: Lbo.LBO_CASES.flatMap((c) => {
      const r = Lbo.calculateLbo(c)!
      return [-0.15, -0.1, -0.05, 0, 0.05, 0.1, 0.15].map((d) => {
        const moic = Math.round((r.moic + d) * 100) / 100
        const irr = Math.round(r.irrPercent + d * 10)
        return { id: c.id, moic, irr, grade: Lbo.gradeLbo(r, moic, irr) }
      })
    }),
    next: [undefined, ...Lbo.LBO_CASES.map((c) => c.id), 'nope'].map((after) => [
      after ?? null,
      Lbo.nextCaseId('standard', after),
    ]),
    drafts: drafts.map((raw) => ({ raw, draft: Lbo.parseDraft(raw) })),
    levels: Lbo.LBO_LEVELS,
  })
})

test('utils goldens', async () => {
  const titles = lessons.map((l) => l.lesson.title)
  const day = 86_400_000
  // Instants near daylight-saving changes in several zones, and an ordinary day.
  const nows = [
    Date.UTC(2026, 9, 15, 12),
    Date.UTC(2026, 2, 8, 9, 30),
    Date.UTC(2026, 2, 29, 1, 30),
    Date.UTC(2026, 3, 5, 3),
    Date.UTC(2026, 9, 4, 14),
    Date.UTC(2026, 10, 1, 6, 30),
    Date.UTC(2027, 0, 1, 0, 0),
    Date.UTC(2026, 8, 6, 12),
  ]
  const offsets = [
    -3 * day,
    -1,
    0,
    1,
    3600_000,
    6 * 3600_000,
    20 * 3600_000,
    day,
    day + 1,
    30 * 3600_000,
    2 * day,
    5 * day,
    6 * day,
    6.9 * day,
    7 * day,
    8 * day,
    40 * day,
    400 * day,
  ]
  await out('wave1-utils.json', {
    midSentence: [
      ...EDGE,
      'LBO  Basics\tand\u00a0more',
      'Ünited Kingdom',
      'aÉB',
      'x\u2028Y Z',
      ...every(titles, 3),
    ].map((t) => [t, midSentence(t)]),
    relativeDay: zoned(() =>
      nows.flatMap((now) => offsets.map((o) => [now - o, now, relativeDay(now - o, now)])),
    ),
  })
})

test('goals and learner goldens', async () => {
  // goals.ts and learner.ts read their saved value once, at import, from localStorage.
  const store = new Map<string, string>()
  vi.stubGlobal('localStorage', {
    getItem: (k: string) => store.get(k) ?? null,
    setItem: (k: string, v: string) => void store.set(k, v),
    clear: () => store.clear(),
  })
  const saved = [
    null,
    '',
    'not json',
    'null',
    '5',
    '[]',
    '"x"',
    '{}',
    '{"interviewDate":"2026-11-20","bank":"Goldman Sachs","weeklyGoal":30}',
    '{"interviewDate":"2026-1-20","bank":"  JPM  ","weeklyGoal":15}',
    '{"interviewDate":"2026-99-99","bank":7,"weeklyGoal":"20"}',
    '{"interviewDate":"2026-02-29"}',
    '{"interviewDate":"2028-02-29"}',
    '{"interviewDate":"2100-02-29"}',
    '{"interviewDate":"2026-04-31"}',
    '{"interviewDate":"0099-01-01"}',
    '{"interviewDate":null,"bank":null,"weeklyGoal":null}',
    '{"interviewDate":20261120,"weeklyGoal":50}',
    '{"interviewDate":"２０２６-11-20","weeklyGoal":10.0}',
    '{"interviewDate":"2026-11-20 ","weeklyGoal":10.5}',
    `{"bank":"${'b'.repeat(70)}"}`,
    `{"bank":" ${'\\ud83d\\ude00'.repeat(31)}"}`,
    '{"bank":"\\u00a0Morgan\\ufeff"}',
    '{"bank":"x\\u0085"}',
    '{"weeklyGoal":0}',
    '{"weeklyGoal":true}',
  ]
  const readGoals = (text: string | null) => {
    localStorage.clear()
    if (text !== null) localStorage.setItem('goals', text)
    vi.resetModules()
    return import('@/lib/goals').then((m) => m.currentGoals())
  }
  const goals = []
  for (const text of saved) goals.push({ text, goals: await readGoals(text) })
  const dates = [
    '2026-10-15',
    '2026-10-16',
    '2026-10-17',
    '2026-10-14',
    '2026-11-01',
    '2026-11-02',
    '2027-03-14',
    '2026-03-09',
    '2026-03-29',
    '2026-04-05',
    '2026-02-30',
    '2026-13-01',
    '2026-00-10',
    '0099-01-01',
    '2026-09-06',
    '2026-09-07',
  ]
  const nows = [
    Date.UTC(2026, 9, 15, 12),
    Date.UTC(2026, 9, 15, 2),
    Date.UTC(2026, 9, 15, 23),
    Date.UTC(2026, 2, 8, 9, 30),
    Date.UTC(2026, 2, 28, 23, 30),
    Date.UTC(2026, 3, 4, 13),
    Date.UTC(2026, 8, 5, 12),
  ]
  const lines = zoned(() => {
    vi.useFakeTimers()
    const rows = nows.flatMap((now) => {
      vi.setSystemTime(now)
      return dates.flatMap((date, i) =>
        (i % 3 ? [''] : ['', 'Goldman Sachs']).map((bank) => [
          date,
          bank,
          now,
          daysUntil(date, now),
          interviewLine(date, bank),
        ]),
      )
    })
    vi.useRealTimers()
    return rows
  })
  const learnerSaved = [
    null,
    '',
    'not json',
    'null',
    '[]',
    '"x"',
    '7',
    '{}',
    '{"name":"Ana","declined":false}',
    '{"name":"  Mary   Ann  ","declined":true}',
    '{"name":"\\u00a0Zoë\\t\\nX\\u0085","declined":"true"}',
    '{"name":5,"declined":1}',
    '{"name":null,"declined":true}',
    '{"declined":true}',
    '{"name":"\\u2028a\\u2029\\u3000b\\ufeff"}',
  ]
  const readLearner = async (text: string | null) => {
    localStorage.clear()
    if (text !== null) localStorage.setItem('learner', text)
    vi.resetModules()
    return (await import('@/lib/learner')).currentLearner()
  }
  const learners = []
  for (const text of learnerSaved) learners.push({ text, learner: await readLearner(text) })
  await out('wave1-stores.json', {
    MAX_BANK,
    NAME_MAX,
    goals,
    // [date, bank, now, daysUntil, interviewLine] in each time zone.
    interview: lines,
    cleanName: EDGE.map((n) => [n, cleanName(n)]),
    graphemes: [
      ...EDGE,
      '\u{1F44B}\u{1F3FD}',
      'क्षि',
      '\u1100\u1161\u11a8',
      'a\u200db',
      '\u{1F3F3}\u{FE0F}\u{200D}\u{1F308}',
      '\r\n\n',
      'Zoë',
    ].map((n) => [n, graphemes(n)]),
    learners,
  })
})

test('AI reply goldens', async () => {
  type Schema = AI.ReplySchema
  // The schema with the web's defaults spelled out (array bounds 0 to 200, required keys sorted),
  // the shape the Swift test builds from its own schema.
  const shape = (s: Schema): unknown => ({
    type: s.type,
    ...(s.enum ? { enum: s.enum } : {}),
    ...(s.type === 'array'
      ? { minItems: s.minItems ?? 0, maxItems: s.maxItems ?? 200, items: shape(s.items!) }
      : {}),
    ...(s.type === 'object'
      ? {
          properties: Object.fromEntries(
            Object.entries(s.properties!).map(([k, v]) => [k, shape(v)]),
          ),
          required: [...s.required!].sort(),
        }
      : {}),
  })
  // A valid value for a schema, and the ways each part of it can go wrong.
  const valid = (s: Schema): unknown =>
    s.type === 'string'
      ? ((s.enum?.[0] as string | undefined) ?? 'text')
      : s.type === 'boolean'
        ? false
        : s.type === 'array'
          ? Array.from({ length: s.minItems ?? 1 }, () => valid(s.items!))
          : Object.fromEntries(Object.entries(s.properties!).map(([k, v]) => [k, valid(v)]))
  const variants = (s: Schema): unknown[] => {
    const v = valid(s)
    if (s.type === 'string')
      return [
        v,
        1,
        null,
        true,
        s.enum ? 'not-a-choice' : '',
        'x'.repeat(65_536),
        'x'.repeat(65_537),
        '\u{1F600}'.repeat(32_768),
        '\u{1F600}'.repeat(32_769),
      ]
    if (s.type === 'boolean') return [true, false, 0, 'false', null]
    if (s.type === 'array') {
      const item = valid(s.items!)
      const min = s.minItems ?? 0
      const max = s.maxItems ?? 200
      return [
        v,
        {},
        'x',
        Array(max).fill(item),
        Array(max + 1).fill(item),
        ...(min > 0 ? [Array(min - 1).fill(item)] : []),
        ...variants(s.items!)
          .slice(1, 4)
          .map((bad) => [...Array(Math.max(min - 1, 0)).fill(item), bad]),
      ]
    }
    const o = v as Record<string, unknown>
    return [
      o,
      [],
      null,
      'x',
      { ...o, extra: 1 },
      ...Object.keys(o).flatMap((k) => {
        const { [k]: _, ...rest } = o
        return [
          rest,
          { ...o, [k]: null },
          ...variants(s.properties![k])
            .slice(1, 5)
            .map((bad) => ({ ...o, [k]: bad })),
        ]
      }),
    ]
  }
  const ids = ['concept-a', 'concept-b']
  const schemas: [string, unknown[], Schema][] = [
    ['drillAttemptReply', [false, 2], AI.drillAttemptReply(false, 2)],
    ['drillAttemptReply', [true, 3], AI.drillAttemptReply(true, 3)],
    ['drillAttemptReply', [false, 0], AI.drillAttemptReply(false, 0)],
    ['drillExplainReply', [], AI.drillExplainReply],
    ['drillChatReply', [], AI.drillChatReply],
    ['sessionReply', [ids], AI.sessionReply(ids)],
    ['sessionReply', [[]], AI.sessionReply([])],
    ['interviewSummaryReply', [], AI.interviewSummaryReply],
    ['interviewFollowUpReply', [2], AI.interviewFollowUpReply(2)],
    ['interviewAnswerReply', [4], AI.interviewAnswerReply(4)],
    [
      'coordinatorReply',
      [[...ROLES], [...CHAPTERS]],
      AI.coordinatorReply([...ROLES], [...CHAPTERS]),
    ],
  ]
  // A long value is stored as a count of repeats, so the file stays small.
  const pack = (x: unknown): unknown => {
    if (typeof x === 'string' && x.length > 64) {
      const unit = [...x][0]
      if (unit.repeat([...x].length) === x) return { text: unit, count: [...x].length }
    }
    if (
      Array.isArray(x) &&
      x.length > 8 &&
      x.every((y) => JSON.stringify(y) === JSON.stringify(x[0]))
    )
      return { repeat: pack(x[0]), count: x.length }
    if (Array.isArray(x)) return { list: x.map(pack) }
    if (x && typeof x === 'object')
      return { object: Object.fromEntries(Object.entries(x).map(([k, v]) => [k, pack(v)])) }
    return { value: x }
  }
  await out('wave1-aireplies.json', {
    schemas: schemas.map(([name, args, schema]) => ({
      name,
      args,
      shape: shape(schema),
      values: variants(schema).map((value) => ({
        value: pack(value),
        ok: AI.validReply(schema, value),
      })),
    })),
  })
})
