import type { Chapter } from '@/data/curriculum'
import type { Page } from '@/data/nav'
import { ASK_PATH } from './coachBridge'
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
//   /questions                  Question Bank list (filters in the query, below)
//   /questions/ACC-12           one question (same query: the list it's stepping through)
//   /questions?list=sets        the student's study sets; list=set&set=<id> one set, in its order
//   /questions?list=mine        the student's own questions (MY-1…), opened as /questions/MY-1?list=mine
//   /sessions?topic=valuation   Study Sessions, on a topic tab
//   /sessions/acc-fs-1          one study session
//   /coach                      the AI Coach start screen; /ask is Ask's chat (the embedded Coach)
//   /mock-interviews/new, /mock-interviews/<id>   a mock's setup, run or results (a bare
//                               /mock-interviews opens the start screen in Mock interview)
//   /progress (old /report-card and /focus-areas links land there too)
//   /progress/test              the placement test; /progress?plan opens the study plan
// "/" and anything unknown show Progress, the landing page.
export const PAGE_PATH: Record<Page, string> = {
  'question-bank': '/questions',
  coaching: '/sessions',
  'mock-interviews': '/mock-interviews',
  'report-card': '/progress',
  'resume-builder': '/resume-builder',
  coach: '/coach',
  ask: ASK_PATH,
  books: '/books',
  'practice-tools': '/practice-tools',
  'paper-lbo': '/paper-lbo',
  networking: '/networking',
}

// Inside Progress: the placement test, and the study plan's dialog.
export const TEST_PATH = `${PAGE_PATH['report-card']}/test`
export const PLAN_PATH = `${PAGE_PATH['report-card']}?plan`

export function pageOf(path: string): Page {
  if (path === '/focus-areas' || path === '/report-card') return 'report-card'
  const hit = (Object.entries(PAGE_PATH) as [Page, string][]).find(
    ([, p]) => path === p || path.startsWith(`${p}/`),
  )
  return hit ? hit[0] : 'report-card'
}

// The part of the path after a page's own, e.g. "ACC-12" in /questions/ACC-12.
export const subpath = (path: string, page: Page) =>
  decodeURIComponent(path.slice(PAGE_PATH[page].length + 1)) || null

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
  slug === 'all' ? 'all' : (slug && SLUG_TOPIC[slug]) || null

// What the Question Bank list is showing. `yours` is the role's list (see data/relevance); a bare
// /questions opens on it. On All questions `topic` is the topic shown (null when the URL doesn't
// say, so a question link without one can default to the question's own topic); on your list it's
// a topic filter, null for every topic.
export type QuestionView = {
  yours: boolean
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
}

// One value per filter (an older link with several keeps the first), unless `max` allows more:
// tags, since Mastered and Weak can be on together.
const pick = <T extends string>(raw: string | null, allowed: readonly { id: T }[], max = 1) =>
  allowed
    .map((a) => a.id)
    .filter((id) => raw?.split(',').includes(id))
    .slice(0, max)

export function readQuestionView(params: URLSearchParams): QuestionView {
  return {
    yours: params.get('list') === 'yours',
    mine: params.get('list') === 'mine',
    topic: topicFromSlug(params.get('topic')),
    // Older links name the tiers must-know and essential.
    tiers: pick(
      params.get('tier')?.replace('must-know', 'always').replace('essential', 'usually') ?? null,
      LIST_TIERS,
    ),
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
    tags: pick(params.get('tag'), TAGS, Infinity),
    starred: params.get('starred') === '1',
    concept: params.get('concept'),
    sort: SORTS.find((s) => s.id === params.get('sort'))?.id ?? 'number',
    page: Math.max(1, Number(params.get('page')) || 1),
    set:
      params.get('list') === 'sets'
        ? ''
        : params.get('list') === 'set'
          ? (params.get('set') ?? '')
          : null,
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
  const params = new URLSearchParams()
  // Your list unfiltered is just /questions; filtered, or a question opened from it, says so.
  const filtered =
    !!view.topic ||
    view.tiers.length > 0 ||
    view.difficulties.length > 0 ||
    view.scores.length > 0 ||
    view.tags.length > 0 ||
    view.starred ||
    (!!view.sort && view.sort !== 'number')
  if (view.yours && (number || filtered)) params.set('list', 'yours')
  if (view.topic) params.set('topic', topicSlug(view.topic))
  if (view.tiers.length) params.set('tier', view.tiers.join(','))
  if (view.q) params.set('q', view.q)
  if (view.difficulties.length) params.set('difficulty', view.difficulties.join(','))
  if (view.scores.length) params.set('score', view.scores.join(','))
  if (view.tags.length) params.set('tag', view.tags.join(','))
  if (view.starred) params.set('starred', '1')
  if (view.concept) params.set('concept', view.concept)
  if (view.sort && view.sort !== 'number') params.set('sort', view.sort)
  if (number && drill) params.set('drill', '1')
  if (!number && view.page > 1) params.set('page', String(view.page))
  const query = params.toString()
  return `${PAGE_PATH['question-bank']}${number ? `/${number}` : ''}${query ? `?${query}` : ''}`
}
