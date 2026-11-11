import { act, renderHook, waitFor } from '@testing-library/react'
import { postingsFor, programOf, readFeeds } from './jobFeeds'

const load = () => import('./jobFeeds')
// Fixed clock: sources refreshed at local noon on 2026-10-20.
const refreshed = new Date(2026, 9, 20, 12).getTime()
const now = refreshed + 60_000
const id = (n: number) => n.toString(16).padStart(24, '0')
const source = (company: string, extra: Record<string, unknown> = {}) => ({
  id: company,
  company,
  firmType: 'ib',
  url: 'https://example.com/careers',
  updatedAt: refreshed / 1000,
  error: '',
  stale: false,
  group: 'bb',
  coverage: 'live',
  ...extra,
})
const job = (n: number, company: string, role: string, extra: Record<string, unknown> = {}) => ({
  id: id(n),
  role,
  company,
  firmType: 'ib',
  location: 'New York',
  posted: '',
  url: `https://example.wd1.myworkdayjobs.com/job/${n}`,
  group: 'bb',
  ...extra,
})

// Titles from the banks' own feeds (October 2026), plus the edge cases.
test.each([
  ['2028 Summer Analyst (New York)', 'sa-2028'],
  ['Banking - Investment Banking, Summer Analyst, Hong Kong – APAC, 2027', 'sa-2027'],
  ['Investment Banking - Summer Internship Program, Tokyo - Japan, 2027', 'sa-2027'],
  ['Mizuho | Greenhill - Investment Banking Internship 2027 (Stockholm)', 'sa-2027'],
  [
    '2027 Summer Financial Analyst (Class of 2028), Corporate Valuation Advisory Services',
    'sa-2027',
  ],
  ['Investment Banking Summer Analyst, Class of 2028', 'sa-2027'],
  ['Investment Banking Financial Analyst | Atlanta, Business Services (Class of 2027)', 'ft-2027'],
  ['2027 | EMEA | Frankfurt | Investment Banking, Classic | New Analyst', 'ft-2027'],
  ['2027 July Strategic Insights Full Time Analyst (San Francisco)', 'ft-2027'],
  ['Banking, Investment Banking, Full Time Analyst, Paris, France 2027', 'ft-2027'],
  ['2028 | Japan | Tokyo | Investment Banking | New Analyst', 'ft-2028'],
  ['2027 Technology, Media & Telecom Investment Banking Summer Analyst', 'sa-2027'],
  ['Investment Banking Summer Analyst (Rising Seniors) 2027', 'sa-2027'],
  ['2027 Technology Summer Analyst Program', null],
  ['Investment Banking Early Insight Program', 'insight'],
  ['Sophomore Discovery Day', 'insight'],
  ['Investment Banking Summer Analyst', null],
  ['Internship - Automotive Investment Banking - Dubai', null],
  ['2026 Investment Banking Summer Analyst', null],
  ['2027/2028 Investment Banking Summer Analyst', null],
  ['2027 | Americas | Chicago | Investment Banking | Summer Associate', null],
  ['2027 | EMEA | Paris | Investment Banking, Classic | Seasonal/Off Cycle Internship', null],
  ['Banking, Investment Banking, Placement Analyst, Madrid - Spain 2027', null],
  ['2027 Off-Cycle Analyst (Singapore)', null],
  ['2027 Equity Research Summer Analyst', null],
  ['2027 Investment Banking Operations Summer Analyst', null],
  ['Investment Banking Vice President', null],
])('%s → %s', (title, program) => expect(programOf(title)).toBe(program))

test('postings are matched to listed firms, dated and checked', () => {
  const feeds = readFeeds(
    {
      sources: [
        source('Moelis & Co.'),
        // The feed sends seconds with a fraction.
        source('Citi', { updatedAt: refreshed / 1000 + 0.908596 }),
        source('Goldman Sachs', { error: 'Could not refresh this firm.' }),
        source('Greenhill'),
        // One of Houlihan Lokey's two boards failed, so neither dates its postings.
        source('Houlihan Lokey'),
        source('Houlihan Lokey', { id: 'hl-lateral', error: 'Could not refresh this firm.' }),
        // A refresh time in the future is not trusted.
        source('Baird', { updatedAt: (now + 10 * 60_000) / 1000 }),
        source('Blackstone', { firmType: 'pe' }),
        source('Lazard', { coverage: 'website', updatedAt: 0 }),
      ],
      jobs: [
        job(1, 'Moelis & Co.', '2027 Summer Analyst', { posted: 'Posted Today' }),
        job(2, 'Citi', '2027 Investment Banking Summer Analyst', { posted: 'Posted 3 Days Ago' }),
        job(3, 'Citi', '2028 Investment Banking Summer Analyst', { posted: 'Posted Yesterday' }),
        job(4, 'Citi', '2027 Full-Time Analyst', { posted: 'Posted 30+ Days Ago' }),
        job(5, 'Citizens', '2027 Summer Analyst'),
        job(6, 'Blackstone', '2027 Summer Analyst', { firmType: 'pe' }),
        job(7, 'Greenhill', '2027 Greenhill Summer Analyst'),
        job(8, 'Citi', '2027 Summer Analyst', { url: 'http://jobs.citi.com/1' }),
        job(9, 'Raine Group', '2027 Summer Analyst', {
          posted: '2026-10-18T09:00:00',
          url: 'https://jobs.lever.co/raine/1',
        }),
        job(10, 'LionTree', '2027 Summer Analyst', {
          posted: '2026-10-18T09:00:00Z',
          url: 'https://job-boards.greenhouse.io/liontree/jobs/1',
        }),
        job(11, 'Goldman Sachs', '2027 Summer Analyst', { posted: 'Posted Today' }),
        job(12, 'Houlihan Lokey', '2027 Summer Analyst', { posted: 'Posted Today' }),
        job(13, 'Baird', '2027 Summer Analyst', { posted: 'Posted Today' }),
        job(14, 'Citi', '2027 Summer Analyst', { posted: '2026-02-30' }),
        job(1, 'Citi', 'Duplicate id 2027 Summer Analyst'),
      ],
    },
    now,
  )
  expect([...feeds.firms].sort()).toEqual(['Citi', 'Mizuho', 'Moelis & Company'])
  expect(feeds.updatedAt).toBe(refreshed + 909)
  expect(feeds.postings.map((p) => [p.firm, p.program, p.opened])).toEqual([
    ['Moelis & Company', 'sa-2027', '2026-10-20'],
    ['Citi', 'sa-2027', '2026-10-17'],
    ['Citi', 'sa-2028', '2026-10-19'],
    ['Citi', 'ft-2027', null],
    // Citizens is its own listed firm, never Citi.
    ['Citizens', 'sa-2027', null],
    // Greenhill is part of Mizuho.
    ['Mizuho', 'sa-2027', null],
    ['Raine Group', 'sa-2027', '2026-10-18'],
    // Greenhouse's date is the last edit.
    ['LionTree', 'sa-2027', null],
    // Not dated: a failed board, a future refresh time, a day that doesn't exist.
    ['Goldman Sachs', 'sa-2027', null],
    ['Houlihan Lokey', 'sa-2027', null],
    ['Baird', 'sa-2027', null],
    ['Citi', 'sa-2027', null],
  ])
})

test('the tracker feed adds deadlines and postings that came down; only US places stay', () => {
  const feeds = readFeeds(
    {
      sources: [source('Evercore'), source('Lazard')],
      jobs: [
        job(1, 'Evercore', '2028 Summer Analyst', { closes: '2026-11-15' }),
        job(2, 'Lazard', '2027 Summer Analyst', { closes: '2026-09-30', closed: true }),
        job(3, 'Lazard', '2027 Spring Insight Programme', { location: 'London, United Kingdom' }),
        job(4, 'Evercore', '2028 Summer Analyst', { location: 'New York; London', closes: 'soon' }),
      ],
    },
    now,
  )
  expect(feeds.postings.map((p) => [p.firm, p.program, p.closes, p.closed, p.location])).toEqual([
    ['Evercore', 'sa-2028', '2026-11-15', false, 'New York'],
    ['Lazard', 'sa-2027', '2026-09-30', true, 'New York'],
    ['Evercore', 'sa-2028', null, false, 'New York'],
  ])
  // A posting that came down sorts after the open ones
  expect(postingsFor(feeds.postings, 'Lazard', 'sa-2027')[0].closed).toBe(true)
})

test('a bank whose boards were all read on different days is still read, but its relative dates are not counted', () => {
  const dayBefore = refreshed / 1000 - 86_400
  const feeds = readFeeds(
    {
      sources: [source('Citi'), source('Citi', { id: 'citi-campus', updatedAt: dayBefore })],
      jobs: [job(1, 'Citi', '2027 Summer Analyst', { posted: 'Posted Today' })],
    },
    now,
  )
  expect([...feeds.firms]).toEqual(['Citi'])
  expect(feeds.postings[0].opened).toBeNull()
})

test('postingsFor: one firm and program, newest first, undated last, then A to Z', () => {
  const posting = (role: string, opened: string | null, program = 'sa-2027' as const) => ({
    id: id(role.length),
    firm: 'Citi',
    program,
    role,
    url: 'https://jobs.citi.com/1',
    location: '',
    opened,
    closes: null,
    closed: false,
  })
  const postings = [
    posting('b', null),
    posting('a', null),
    posting('old', '2026-09-01'),
    posting('new', '2026-10-01'),
    posting('other', '2026-10-02', 'ft-2027' as never),
  ]
  expect(postingsFor(postings, 'Citi', 'sa-2027').map((p) => p.role)).toEqual([
    'new',
    'old',
    'a',
    'b',
  ])
})

describe('the store', () => {
  beforeEach(() => {
    vi.resetModules()
    vi.useFakeTimers({ shouldAdvanceTime: true, toFake: ['setTimeout', 'clearTimeout'] })
  })
  afterEach(() => {
    vi.clearAllTimers()
    vi.useRealTimers()
    vi.unstubAllGlobals()
    vi.restoreAllMocks()
  })
  const response = { sources: [source('Citi')], jobs: [job(1, 'Citi', '2027 Summer Analyst')] }
  const ok = () => new Response(JSON.stringify(response))
  const cache = (postings: unknown[]) =>
    localStorage.setItem(
      'job-feeds',
      JSON.stringify({
        v: 1,
        fetchedAt: 1,
        data: { updatedAt: refreshed, firms: ['Citi'], postings },
      }),
    )

  test('loads the feed, sends nothing about the student and caches the result', async () => {
    const fetch = vi.fn().mockResolvedValue(ok())
    vi.stubGlobal('fetch', fetch)
    const { useJobFeeds } = await load()
    const { result } = renderHook(() => useJobFeeds())
    expect(result.current).toMatchObject({ status: 'loading', isRefreshing: true, postings: [] })
    await waitFor(() => expect(result.current.status).toBe('ready'))
    expect(result.current).toMatchObject({ isRefreshing: false, refreshError: null })
    expect(result.current.lastFetchedAt).toBeGreaterThan(0)
    expect(result.current.postings.map((p) => p.firm)).toEqual(['Citi'])
    // The tracker feed is a plain GET: no body, nothing about the student
    expect(fetch).toHaveBeenCalledTimes(1)
    expect(fetch.mock.calls[0][0]).toBe('/api/tracker')
    expect(fetch.mock.calls[0][1].body).toBeUndefined()
    expect(JSON.parse(localStorage.getItem('job-feeds')!).data.postings).toEqual(
      result.current.postings,
    )
  })

  test('an older gateway without the tracker feed falls back to the Resume Builder feed', async () => {
    const fetch = vi
      .fn()
      .mockResolvedValueOnce(new Response('{}', { status: 404 }))
      .mockResolvedValue(ok())
    vi.stubGlobal('fetch', fetch)
    const { useJobFeeds } = await load()
    const { result } = renderHook(() => useJobFeeds())
    await waitFor(() => expect(result.current.status).toBe('ready'))
    expect(fetch.mock.calls[1][0]).toBe('/api/jobs')
    expect(fetch.mock.calls[1][1].body).toBe('{"refresh":false}')
  })

  test('a gateway that has read no board yet keeps what is shown and asks again shortly', async () => {
    const warming = { sources: [source('Citi', { updatedAt: 0 })], jobs: [] }
    const fetch = vi
      .fn()
      .mockResolvedValueOnce(new Response(JSON.stringify(warming)))
      .mockResolvedValue(ok())
    vi.stubGlobal('fetch', fetch)
    const { useJobFeeds } = await load()
    const { result } = renderHook(() => useJobFeeds())
    await waitFor(() => expect(result.current.isRefreshing).toBe(false))
    expect(result.current.status).toBe('loading')
    await act(() => vi.advanceTimersByTimeAsync(20_000))
    await waitFor(() => expect(result.current.status).toBe('ready'))
    expect(result.current.postings.map((p) => p.firm)).toEqual(['Citi'])
  })

  test('a warming gateway is asked at most 15 times, then again when the tab comes back', async () => {
    const warming = () =>
      new Response(JSON.stringify({ sources: [source('Citi', { updatedAt: 0 })], jobs: [] }))
    const fetch = vi.fn().mockImplementation(async () => warming())
    vi.stubGlobal('fetch', fetch)
    const { useJobFeeds } = await load()
    renderHook(() => useJobFeeds())
    await act(() => vi.advanceTimersByTimeAsync(20 * 20_000))
    expect(fetch).toHaveBeenCalledTimes(15)
    Object.defineProperty(document, 'visibilityState', { value: 'hidden', configurable: true })
    document.dispatchEvent(new Event('visibilitychange'))
    Object.defineProperty(document, 'visibilityState', { value: 'visible', configurable: true })
    document.dispatchEvent(new Event('visibilitychange'))
    await act(() => vi.advanceTimersByTimeAsync(0))
    expect(fetch).toHaveBeenCalledTimes(16)
  })

  test('a failed request is reported, keeps a valid cache and is retried', async () => {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => {})
    const good = readFeeds(response, now).postings[0]
    cache([good, { ...good, id: 'bad' }, { ...good, url: 'javascript:alert(1)' }, null])
    const fetch = vi.fn().mockRejectedValueOnce(new Error('offline')).mockResolvedValue(ok())
    vi.stubGlobal('fetch', fetch)
    const { useJobFeeds } = await load()
    const { result } = renderHook(() => useJobFeeds())
    await waitFor(() => expect(result.current.refreshError).toBe('offline'))
    expect(warn).toHaveBeenCalledWith(
      'Job postings could not be loaded; showing the last saved ones.',
      new Error('offline'),
    )
    expect(result.current).toMatchObject({ status: 'ready', postings: [good], lastFetchedAt: 1 })
    // Tried again 10 seconds later
    await act(() => vi.advanceTimersByTimeAsync(10_000))
    await waitFor(() => expect(result.current.refreshError).toBeNull())
    expect(fetch).toHaveBeenCalledTimes(2)
  })

  test('a damaged cache and an unreadable response are both reported, showing nothing', async () => {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => {})
    localStorage.setItem('job-feeds', '{not json')
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue(new Response('{"error":"down"}')))
    const { useJobFeeds } = await load()
    const { result } = renderHook(() => useJobFeeds())
    await waitFor(() => expect(result.current.status).toBe('unavailable'))
    expect(warn.mock.calls.map(([message]) => message)).toEqual([
      'Saved job postings could not be read; waiting for the feed.',
      'Job postings could not be loaded; showing the last saved ones.',
    ])
    expect(result.current).toMatchObject({
      postings: [],
      refreshError: 'The job feed sent no jobs list.',
    })
  })
})
