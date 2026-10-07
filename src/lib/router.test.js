import { JSDOM } from 'jsdom'
import { afterEach, expect, it, vi } from 'vitest'
import { currentUrl, historyState, navigate } from './router'
import { goToAIWorkspace, goToPage, rememberPlace } from './lastPlace'

afterEach(() => vi.unstubAllGlobals())

it.each(['file:///tmp/Interview%20Prep.html', 'https://example.test/'])(
  'preserves routes, queries, and state at %s',
  (url) => {
    const dom = new JSDOM('', { url })
    vi.stubGlobal('window', dom.window)
    navigate('/questions/ACC-1?topic=accounting', { state: { fromList: true } })
    expect(currentUrl().pathname).toBe('/questions/ACC-1')
    expect(currentUrl().searchParams.get('topic')).toBe('accounting')
    expect(historyState()).toEqual({ fromList: true })
    navigate('/sessions/acc-fs-1?c=saved', { replace: true })
    expect(currentUrl().pathname).toBe('/sessions/acc-fs-1')
    expect(currentUrl().searchParams.get('c')).toBe('saved')
    if (url.startsWith('file:')) {
      expect(dom.window.location.pathname).toBe('/tmp/Interview%20Prep.html')
      expect(dom.window.location.hash).toBe('#/sessions/acc-fs-1?c=saved')
    }
    dom.window.close()
  },
)

it('sidebar navigation restores the destination and starts at the page heading', () => {
  const scroll = vi.spyOn(window, 'scrollTo')
  rememberPlace('/questions/ACC-1', 'topic=accounting')
  goToPage('question-bank', 'report-card')
  expect(currentUrl().pathname).toBe('/questions/ACC-1')
  expect(scroll).toHaveBeenCalledWith(0, 0)
  scroll.mockRestore()
})

it('one AI workspace remembers its last mode and separate mode destinations', () => {
  rememberPlace('/sessions/acc-fs-1', 'c=saved&focus=working-capital&from=ACC-2')
  rememberPlace('/mock-interviews/new', 'start=needs-work')
  rememberPlace('/coach', '')
  goToAIWorkspace('report-card')
  expect(currentUrl().pathname).toBe('/coach')
  goToPage('coaching', 'coach')
  expect(currentUrl().pathname).toBe('/sessions/acc-fs-1')
  expect(currentUrl().searchParams.get('c')).toBe('saved')
  expect(currentUrl().searchParams.get('from')).toBe('ACC-2')
  goToPage('mock-interviews', 'coaching')
  expect(currentUrl().pathname).toBe('/mock-interviews/new')
  expect(currentUrl().searchParams.get('start')).toBe('needs-work')
})
