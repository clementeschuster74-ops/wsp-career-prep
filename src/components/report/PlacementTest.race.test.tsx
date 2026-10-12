import { act, render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { currentProgress, resetProgress, savePlacement } from '@/data/progress'
import { PlacementTest } from './PlacementTest'

test('reset wins over placement scoring that finishes later', async () => {
  resetProgress()
  window.history.replaceState(null, '', '/progress/test')
  savePlacement(() => ({
    role: 'Investment Banking',
    items: ['acc-statements-001'],
    startedAt: Date.now(),
    byRules: 0,
  }))
  let finish!: (value: unknown) => void
  vi.stubGlobal(
    'fetch',
    () =>
      new Promise((resolve) => {
        finish = resolve
      }),
  )
  render(<PlacementTest />)
  const user = userEvent.setup()
  await user.type(screen.getByRole('textbox', { name: 'Your answer' }), 'Synthetic answer')
  await user.click(screen.getByRole('button', { name: 'Submit answer' }))
  await waitFor(() => expect(finish).toBeTypeOf('function'))
  act(() => resetProgress())
  await act(async () => {
    finish({ ok: false })
  })
  expect(currentProgress().placement).toBeUndefined()
  expect(Object.keys(currentProgress().drills)).toHaveLength(0)
  await user.click(screen.getByRole('button', { name: 'Start the test' }))
  await user.click(screen.getByRole('button', { name: 'I don’t know' }))
  expect(Object.keys(currentProgress().drills)).toHaveLength(1)
  vi.unstubAllGlobals()
})
