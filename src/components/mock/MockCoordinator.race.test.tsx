import { act, render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { currentProgress, resetProgress } from '@/data/progress'
import { MockCoordinator } from './MockCoordinator'

test('reset prevents a pending setup from creating an interview', async () => {
  resetProgress()
  let finish!: (value: unknown) => void
  vi.stubGlobal(
    'fetch',
    () =>
      new Promise((resolve) => {
        finish = resolve
      }),
  )
  render(<MockCoordinator start={null} />)
  await userEvent
    .setup()
    .type(screen.getByRole('textbox', { name: 'Message the coordinator' }), 'Start now{Enter}')
  await waitFor(() => expect(finish).toBeTypeOf('function'))
  act(() => resetProgress())
  await act(async () => {
    finish({
      ok: true,
      json: async () => ({
        role: 'unchanged',
        mix: 'technical',
        topics_changed: false,
        topics: [],
        difficulty: 'adaptive',
        length: 'quick',
        source: 'all',
        all_of_list: false,
        start: true,
        reply: 'Synthetic late reply.',
        note: '',
      }),
    })
  })
  expect(Object.keys(currentProgress().mocks)).toHaveLength(0)
  expect(screen.queryByText('Synthetic late reply.')).not.toBeInTheDocument()
  vi.unstubAllGlobals()
})
