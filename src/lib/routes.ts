import type { Chapter } from '@/data/curriculum'
import type { Page } from '@/data/nav'
import {
  DIFFICULTIES,
  LIST_TIERS,
  SCORE_BANDS,
  SORTS,
  TAGS,
  type Difficulty,
  type ListTier,
  type ScoreBand,
  type SortId,
  type Tag,
} from '@/data/questionMeta'

// Every screen's address. Pages:
//   /questions                  All questions (old list=drills and list=yours links land here too)
//   /questions?topic=valuation  All questions (filters in the query, below)
//   /questions/ACC-12           one question (same query: the list it's stepping through)
//   /questions?list=sets        the student's study sets; list=set&set=<id> one set, in its order
//   /questions/ACC-12?set=core:accounting&from=/home   a sealed drill: the question in a named
//                               set (see DrillSet), opened from `from`, so it is stepped through
//                               alone and Back and Finish return there
//   /questions?list=mine        the student's own questions (MY-1…), opened as /questions/MY-1?list=mine
//   /questions?list=teasers     Brain Teasers (&game=group-it|order-up&day=2026-10-16, &week=<monday>)
//   /sessions?topic=valuation   Study Sessions, on a topic tab
//   /sessions/acc-fs-1          one study session
//   /coach                      the AI Coach start screen; /ask is Ask's chat (the embedded Coach)
//   /mock-interviews/new, /mock-interviews/<id>   a mock's setup, run or results (a bare
//                               /mock-interviews opens the start screen in Mock interview)
//   /mock-interviews/new?name=Your+Story&q=BEH-1,BEH-2   a mock of exactly those questions
//                               (see mockListUrl)
//   /home (old /progress, /report-card and /focus-areas links land there too)
//   /home/test                  the placement test; /home?plan opens the study plan
//   /home/achievements          every achievement
//   /path                       Path: the five stages as a winding map (old /home/path links too)
//   /applications               the application tracker (?show=<stage|mine>&sort=<id>&q=<text>)
// "/" and anything unknown show Home, the landing page.
// Ask lives outside /coach/: the workspace gateway serves the Coach's own files under that path.
export const ASK_PATH = '/ask'
export const PAGE_PATH: Record<Page, string> = {
  'question-bank': '/questions',
  coaching: '/sessions',
  'mock-interviews': '/mock-interviews',
  'report-card': '/home',
  path: '/path',
  'resume-builder': '/resume-builder',
  coach: '/coach',
  ask: ASK_PATH,
  books: '/books',
  'practice-tools': '/practice-tools',
  'paper-lbo': '/paper-lbo',
  networking: '/networking',
  applications: '/applications',
  'command-center': '/command-center',
}

// Path, the journey (it was Home's /home/path).
export const PATH_PATH = PAGE_PATH.path

// A mock interview of a fixed list of questions (by number, e.g. "BEH-1"), called `name`: it opens
// the coordinator on "Ready to begin?". Home and a study set both start one this way.
export const mockListUrl = (name: string, numbers: string[]) =>
  `${PAGE_PATH['mock-interviews']}/new?${new URLSearchParams({ name, q: numbers.join(',') })}`

// Inside Home: the placement test, and the study plan's dialog.
export const TEST_PATH = `${PAGE_PATH['report-card']}/test`
export const ACHIEVEMENTS_PATH = `${PAGE_PATH['report-card']}/achievements`
export const PLAN_PATH = `${PAGE_PATH['report-card']}?plan`

// Home's old addresses (it was Progress, and before that the Report Card and Focus Areas), each
// with what came after it: /progress/test is /home/test. Home's old Your path is Path now.
const OLD_HOME = /^\/(?:progress|report-card|focus-areas)(?=[/?#]|$)/
const OLD_PATH = /^\/home\/path(?=[?#]|$)/
export function movedHome(url: string) {
  const moved = url.replace(OLD_HOME, PAGE_PATH['report-card']).replace(OLD_PATH, PATH_PATH)
  return moved === url ? null : moved
}

export function pageOf(path: string): Page {
  if (OLD_HOME.test(path)) return 'report-card'
  const hit = (Object.entries(PAGE_PATH) as [Page, string][]).find(
    ([, p]) => path === p || path.startsWith(`${p}/`),
  )
  return hit ? hit[0] : 'report-card'
}

// The part of the path after a page's own, e.g. "ACC-12" in /questions/ACC-12.
export const subpath = (path: string, page: Page) => {
  const part = path.slice(PAGE_PATH[page].length + 1)
  try {
    return decodeURIComponent(part) || null
  } catch {
    return part || null // A malformed % escape (a truncated pasted link) isn't worth a crash.
  }
}

// Short, readable topic names for URLs.
const TOPIC_SLUG: Record<Chapter, string> = {
  Accounting: 'accounting',
  'EV / Equity Value / Capital Structure': 'ev',
  Valuation: 'valuation',
  'M&A': 'ma',
  'LBO / Sponsors': 'lbo',
  'Financial Modeling / Excel Logic': 'modeling',
  'Corporate Finance / Markets': 'markets',
  Brainteasers: 'brainteasers',
  'Industry / Deal Judgment': 'industry',
  'Behavioral / Practical Judgment': 'behavioral',
}
const SLUG_TOPIC = Object.fromEntries(
  Object.entries(TOPIC_SLUG).map(([c, s]) => [s, c as Chapter]),
) as Record<string, Chapter>

export const topicSlug = (t: Chapter | 'all') => (t === 'all' ? 'all' : TOPIC_SLUG[t])
export const topicFromSlug = (slug: string | null): Chapter | 'all' | null =>
  slug === 'all' ? 'all' : slug && Object.hasOwn(SLUG_TOPIC, slug) ? SLUG_TOPIC[slug] : null

// What the Question Bank list is showing. A bare /questions opens on All questions: there `topic` is the topic shown (null when the URL doesn't say, so a question link without
// one can default to the question's own topic).
export type QuestionView = {
  // The role's list (always and often asked) is All questions on those two frequencies. Old
  // list=yours links read as that; this only lets a caller ask for it by name.
  yours: boolean
  // The Brain Teasers tab (list=teasers) and where it is.
  teasers?: TeasersView | null
  // My questions (list=mine): the student's own, with no topic or filters.
  mine?: boolean
  topic: Chapter | 'all' | null
  // How often it's asked for the role: always, usually or sometimes; any when empty.
  tiers: ListTier[]
  q: string
  difficulties: Difficulty[]
  // By the latest drill's score (see SCORE_BANDS).
  scores: ScoreBand[]
  // By the student's own tags (see TAGS), and stars.
  tags: Tag[]
  starred: boolean
  // A concept drill: only the questions that test this concept (from the Report Card).
  concept: string | null
  // How the list is ordered (see SORTS); left out, by number, low to high.
  sort?: SortId
  page: number
  // The Sets tab: '' for the list of sets, else the set shown (or stepped through, in its order).
  set?: string | null
  // A sealed drill: a named set (Core, Depth, Starred...) the question page is limited
  // to, in its frozen order (see lib/run). Apart from `set`, which is the student's own study sets.
  drillSet?: DrillSet | null
  // Where the drill was opened (a path): Back and Finish return there. Setting it seals the drill.
  from?: string | null
  // All questions: also show the questions never asked for the role (hidden otherwise).
  outside?: boolean
}

// The named sets a drill can walk, in the URL as `set=<kind>[:<topic slug>[:<lesson id>]]`:
//   core:accounting    a category's always-asked questions    depth:ma   its often-asked ones
//   starred            every starred question
//   lesson:lbo:lbo-1   one topic's (study session's) prep questions
//   story, stories     Home's Your Story and Behavioral Stories
export type DrillSet =
  | { kind: 'core' | 'depth'; topic: Chapter }
  | { kind: 'lesson'; topic: Chapter; lesson: string }
  | { kind: 'starred' | 'story' | 'stories' }

const YOURS: ListTier[] = ['always', 'usually']
const SET_KINDS = ['core', 'depth', 'lesson', 'starred', 'story', 'stories']

export function drillSetParam(s: DrillSet) {
  return 'topic' in s
    ? [s.kind, topicSlug(s.topic), 'lesson' in s && s.lesson].filter(Boolean).join(':')
    : s.kind
}

export function parseDrillSet(raw: string | null): DrillSet | null {
  const [kind, slug, lesson] = (raw ?? '').split(':')
  if (!SET_KINDS.includes(kind)) return null
  if (kind === 'starred' || kind === 'story' || kind === 'stories') return slug ? null : { kind }
  const topic = topicFromSlug(slug)
  if (!topic || topic === 'all') return null
  if (kind === 'lesson') return lesson ? { kind, topic, lesson } : null
  return lesson ? null : { kind: kind as 'core' | 'depth', topic }
}

// A path inside the app, nothing a link could use to leave it. Tabs and line breaks are out too:
// the URL parser drops them, so "/\t/evil.test" would become "//evil.test".
const appPath = (raw: string | null) =>
  raw && /^\/(?![/\\])/.test(raw) && !/[\t\n\r]/.test(raw) ? raw : null

// Where Brain Teasers is: a week of games, or one game on one day (see components/games).
export type TeasersView = { game?: 'group-it' | 'order-up'; day?: string; week?: string }
const GAME_IDS = ['group-it', 'order-up']

// The options of a filter that are named, in their usual order. Options within a filter add up.
const pick = <T extends string>(raw: string | null, allowed: readonly { id: T }[]) =>
  allowed.map((a) => a.id).filter((id) => raw?.split(',').includes(id))

export function readQuestionView(params: URLSearchParams): QuestionView {
  const list = params.get('list')
  // Without list=set, `set` names a drill's set; it carries its category, which a bare link needs.
  const drillSet = list === 'set' ? null : parseDrillSet(params.get('set'))
  const tiers = pick(
    params.get('tier')?.replace('must-know', 'always').replace('essential', 'usually') ?? null,
    LIST_TIERS,
  )
  return {
    yours: false,
    teasers:
      list === 'teasers'
        ? {
            game: GAME_IDS.find((g) => g === params.get('game')) as TeasersView['game'],
            day: params.get('day') ?? undefined,
            week: params.get('week') ?? undefined,
          }
        : null,
    mine: list === 'mine',
    topic:
      topicFromSlug(params.get('topic')) ??
      (drillSet && 'topic' in drillSet ? drillSet.topic : null),
    // Older links name the tiers must-know and essential, and list=yours is those two.
    tiers: list === 'yours' && !tiers.length ? YOURS : tiers,
    q: params.get('q') ?? '',
    difficulties: pick(params.get('difficulty'), DIFFICULTIES),
    // Older links name number ranges; each goes to the band holding most of it.
    scores: pick(
      params
        .get('score')
        ?.replace(/0-4|5-7/g, 'shaky')
        .replace('8-10', 'almost') ?? null,
      SCORE_BANDS,
    ),
    tags: pick(params.get('tag'), TAGS),
    starred: params.get('starred') === '1',
    concept: params.get('concept'),
    sort: SORTS.find((s) => s.id === params.get('sort'))?.id ?? 'number',
    page: Math.max(1, Number(params.get('page')) || 1),
    set: list === 'sets' ? '' : list === 'set' ? (params.get('set') ?? '') : null,
    drillSet,
    from: appPath(params.get('from')),
    outside: params.get('outside') === '1',
  }
}

// The Sets tab, a set, or one of its questions (stepping through the set). A set has no filters.
export const setsUrl = (set: string, number?: string) =>
  `${PAGE_PATH['question-bank']}${number ? `/${number}` : ''}?${new URLSearchParams(set ? { list: 'set', set } : { list: 'sets' })}`

// Only what's set goes in the URL, so an unfiltered list is just /questions?topic=accounting.
// `drill` opens the question with its drill already started (from the Report Card).
export function questionsUrl(view: QuestionView, number?: string, drill = false) {
  if (view.set != null) return setsUrl(view.set, number)
  if (view.mine) return `${PAGE_PATH['question-bank']}${number ? `/${number}` : ''}?list=mine`
  if (view.teasers) {
    const t = view.teasers
    const own = new URLSearchParams({ list: 'teasers' })
    for (const k of ['game', 'day', 'week'] as const) if (t?.[k]) own.set(k, t[k])
    return `${PAGE_PATH['question-bank']}?${own}`
  }
  const params = new URLSearchParams()
  // A drill's set already names its category.
  const setTopic = view.drillSet && 'topic' in view.drillSet ? view.drillSet.topic : null
  if (view.topic && view.topic !== setTopic) params.set('topic', topicSlug(view.topic))
  const tiers = view.yours && !view.tiers.length ? YOURS : view.tiers
  if (tiers.length) params.set('tier', tiers.join(','))
  if (view.q) params.set('q', view.q)
  if (view.difficulties.length) params.set('difficulty', view.difficulties.join(','))
  if (view.scores.length) params.set('score', view.scores.join(','))
  if (view.tags.length) params.set('tag', view.tags.join(','))
  if (view.starred) params.set('starred', '1')
  if (view.concept) params.set('concept', view.concept)
  if (view.sort && view.sort !== 'number') params.set('sort', view.sort)
  if (view.outside) params.set('outside', '1')
  if (view.drillSet) params.set('set', drillSetParam(view.drillSet))
  if (view.from) params.set('from', view.from)
  if (number && drill) params.set('drill', '1')
  if (!number && view.page > 1) params.set('page', String(view.page))
  const query = params.toString()
  return `${PAGE_PATH['question-bank']}${number ? `/${number}` : ''}${query ? `?${query}` : ''}`
}

// What a drill's `from` path is called, for "Back to …".
export function placeLabel(path: string | null | undefined) {
  if (!path) return 'Questions'
  const [pathname, query = ''] = (movedHome(path) ?? path).split('?')
  const page = pageOf(pathname)
  if (page === 'report-card') return 'Home'
  if (page === 'path') return 'Path'
  if (page === 'coaching')
    return pathname.length > PAGE_PATH.coaching.length + 1 ? 'Study session' : 'Study sessions'
  if (page === 'mock-interviews') return 'Mock interviews'
  if (page !== 'question-bank') return 'Questions'
  // Old Drills and Your list links are All questions now
  const list = new URLSearchParams(query).get('list')
  const named: Record<string, string> = {
    mine: 'My questions',
    sets: 'Sets',
    set: 'Sets',
    teasers: 'Brain Teasers',
  }
  return named[list ?? ''] ?? 'All questions'
}
