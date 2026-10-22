import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
import { CHAPTERS } from '@/data/curriculum'
import {
  PAGE_PATH,
  PLAN_PATH,
  TEST_PATH,
  pageOf,
  questionsUrl,
  readQuestionView,
  setsUrl,
  subpath,
  topicFromSlug,
  topicSlug,
} from '@/lib/routes'

// Real outputs of src/lib/routes.ts for the native parity test (Apple/Tests/RoutesTests.swift).
// The native list has no pages (one continuous list, FEATURES Q-29), so `page` is left out of what
// readQuestionView reads and questionsUrl is given page 1, as the native app never writes ?page=.
// Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/routes.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

test('routes goldens', () => {
  const queries = [
    '',
    'list=yours',
    'list=yours&tier=must-know&score=none',
    'tier=essential,sometimes',
    'tier=sometimes,always,usually',
    'list=all&topic=accounting',
    'topic=all',
    'topic=ma&q=accretion+dilution',
    'topic=nope',
    'topic=',
    'difficulty=hard,easy',
    'difficulty=medium&difficulty=hard',
    'score=8-10,0-4',
    'score=5-7',
    'tag=weak,mastered',
    'tag=weak',
    'tag=bogus',
    'starred=1',
    'starred=true',
    'concept=terminal%20value&topic=valuation',
    'concept=',
    'sort=score-asc',
    'sort=number',
    'sort=bogus',
    'page=0',
    'page=3&topic=lbo',
    'list=sets',
    'list=set&set=abc123',
    'list=set',
    'list=mine',
    'list=mine&topic=accounting',
    'list=yours&topic=all&tier=always&difficulty=hard&score=none&tag=mastered,weak&starred=1&sort=asked&q=net%20income&concept=a%2Fb',
    'q=caf%C3%A9+%26+50%25&topic=ev',
    'q=%E2%9C%93%20*-._~!',
    // Old Drills links (All questions now), Brain Teasers, the outside-role switch, sealed drills and the `from` rules
    'list=drills',
    'list=drills&topic=valuation',
    'list=drills&topic=all',
    'list=teasers',
    'list=teasers&game=group-it&day=2026-10-16&week=2026-10-12',
    'list=teasers&game=bogus&day=nope',
    'topic=valuation&outside=1',
    'outside=0',
    'tier=must-know,essential,sometimes',
    'list=yours&tier=essential',
    'difficulty=hard,easy&score=nailed,shaky&tag=weak,mastered',
    'set=core:accounting&from=/home',
    'set=depth:ma&from=/home/path',
    'set=redo:valuation&from=/questions?list=drills',
    'set=redo:valuation&from=%2Fquestions%3Flist%3Ddrills%26topic%3Dvaluation',
    'set=core:valuation&from=%2Fquestions%3Flist%3Ddrills%26topic%3Dvaluation',
    'set=lesson:lbo:lbo-1&from=/sessions/lbo-1',
    'set=extra:lbo:lbo-1&from=/mock-interviews',
    'set=starred&from=/questions?topic=accounting&starred=1',
    'set=story&from=/home',
    'set=stories&from=/home',
    'set=core:accounting&from=//evil.test',
    'set=core:accounting&from=%2F%5Cevil.test',
    'set=core:accounting&from=%2F%09%2Fevil.test',
    'set=core:accounting&from=%2Fa%0Ab',
    'set=core:accounting&from=https://evil.test',
    'set=core:accounting&from=home',
    'set=core:accounting&from=',
    'set=core:accounting',
    'set=story:accounting&from=/home',
    'set=core&from=/home',
    'set=lesson:lbo&from=/home',
    'set=core:accounting:lbo-1&from=/home',
    'set=bogus&from=/home',
    'list=set&set=abc&from=/home',
    'topic=ma&set=core:accounting&from=/home',
  ]
  const views = queries.map((query) => {
    const view = readQuestionView(new URLSearchParams(query))
    const { page: _page, ...read } = view
    const listed = { ...view, page: 1 }
    return {
      query,
      view: read,
      url: questionsUrl(listed),
      question: questionsUrl(listed, 'ACC-12'),
      drill: questionsUrl(listed, 'ACC-12', true),
    }
  })
  const paths = [
    '/',
    '',
    '/questions',
    '/questions/ACC-12',
    '/questions/MY-1',
    '/questionsx',
    '/sessions',
    '/sessions/acc-fs-1',
    '/coach',
    '/coaching',
    '/ask',
    '/mock-interviews',
    '/mock-interviews/new',
    '/mock-interviews/abc',
    '/progress',
    '/progress/test',
    '/report-card',
    '/focus-areas',
    '/focus-areas/x',
    '/resume-builder',
    '/networking',
    '/books',
    '/practice-tools',
    '/paper-lbo',
    '/nope',
  ]
  const pages = paths.map((path) => ({ path, page: pageOf(path) }))
  const subpaths = [
    ['/questions/ACC-12', 'question-bank'],
    ['/questions', 'question-bank'],
    ['/questions/', 'question-bank'],
    ['/questions/MY%201', 'question-bank'],
    ['/questions/a%2Fb', 'question-bank'],
    ['/sessions/acc-fs-1', 'coaching'],
    ['/mock-interviews/new', 'mock-interviews'],
    ['/progress/test', 'report-card'],
    ['/progress/test/more', 'report-card'],
  ].map(([path, page]) => ({ path, page, sub: subpath(path, page as keyof typeof PAGE_PATH) }))
  const slugs = ['all', ...CHAPTERS.map((c) => topicSlug(c)), 'nope', '', null].map((slug) => ({
    slug,
    topic: topicFromSlug(slug),
  }))
  const topics = (['all', ...CHAPTERS] as const).map((topic) => ({ topic, slug: topicSlug(topic) }))
  const sets = [
    ['', undefined],
    ['', 'ACC-1'],
    ['abc123', undefined],
    ['abc123', 'VAL-3'],
    ['a b&c', 'MY-2'],
  ].map(([set, number]) => ({ set, number: number ?? null, url: setsUrl(set!, number) }))
  out('routes.json', { PAGE_PATH, TEST_PATH, PLAN_PATH, views, pages, subpaths, slugs, topics, sets })
})
