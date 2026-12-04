import { act, render, screen, waitFor } from '@testing-library/react'
import { beforeEach, expect, test } from 'vitest'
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
