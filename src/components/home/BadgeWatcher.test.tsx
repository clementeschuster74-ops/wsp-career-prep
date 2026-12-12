import { act, render, screen, waitFor } from '@testing-library/react'
import { beforeEach, expect, test, vi } from 'vitest'
import { DEFAULT_SETUP } from '@/data/mock'
import { startMock } from '@/data/mockRun'
import { currentProgress, recordDrill, resetProgress, saveMock } from '@/data/progress'
import { questionByNumber } from '@/data/questionIndex'
import { navigate } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { BadgeWatcher } from './BadgeWatcher'

beforeEach(() => resetProgress())

test('an achievement waits for a running mock interview’s results', async () => {
  const mock = startMock(DEFAULT_SETUP, 'Investment Banking', { drills: {}, starred: {} })
  saveMock(mock)
  navigate(`${PAGE_PATH['mock-interviews']}/${mock.id}`)
  render(<BadgeWatcher />)
  act(() =>
    recordDrill(questionByNumber('ACC-5')!.id, { verdict: 'ready', points: ['hit', 'hit', 'hit'] }),
  )
  // Long enough for the badges to load and be awarded, if they were going to be
  await new Promise((r) => setTimeout(r, 200))
  expect(screen.queryByText(/earned/)).not.toBeInTheDocument()
  expect(currentProgress().badges).toEqual({})

  act(() => saveMock({ ...mock, done: true }))
  await waitFor(() => expect(screen.getByText(/earned/)).toBeInTheDocument())
  expect(currentProgress().badges).toHaveProperty('first-nailed')
})

test('leaving a running mock interview awards what it held back; a page opened checks nothing again', async () => {
  const checked = vi.spyOn(await import('@/data/badges'), 'newlyEarned')
  const mock = startMock(DEFAULT_SETUP, 'Investment Banking', { drills: {}, starred: {} })
  saveMock(mock)
  navigate(`${PAGE_PATH['mock-interviews']}/${mock.id}`)
  render(<BadgeWatcher />)
  act(() =>
    recordDrill(questionByNumber('ACC-5')!.id, { verdict: 'ready', points: ['hit', 'hit', 'hit'] }),
  )
  await new Promise((r) => setTimeout(r, 200))
  expect(checked).not.toHaveBeenCalled()
  act(() => navigate(PAGE_PATH['report-card']))
  await waitFor(() => expect(currentProgress().badges).toHaveProperty('first-nailed'))
  // Once for what was held back, once for the progress that recorded it; the checks pass over
  // every drill, so not once more for each page opened after.
  await waitFor(() => expect(checked).toHaveBeenCalledTimes(2))
  act(() => navigate(PAGE_PATH['question-bank']))
  act(() => navigate(PAGE_PATH['report-card']))
  await new Promise((r) => setTimeout(r, 200))
  expect(checked).toHaveBeenCalledTimes(2)
  checked.mockRestore()
})

test('one achievement earned shows its emblem in the toast, once the emblems are here', async () => {
  navigate(PAGE_PATH['report-card'])
  const { container } = render(<BadgeWatcher />)
  act(() =>
    recordDrill(questionByNumber('ACC-5')!.id, {
      verdict: 'needs-work',
      points: ['missed', 'missed', 'missed'],
    }),
  )
  // The badges' checks and the emblems are files of their own: slow to arrive on a busy machine
  const slow = { timeout: 5000 }
  expect(await screen.findByText(/^Achievement earned: /, {}, slow)).toBeInTheDocument()
  await waitFor(
    () => expect(container.querySelector('svg linearGradient')).toBeInTheDocument(),
    slow,
  )
})
