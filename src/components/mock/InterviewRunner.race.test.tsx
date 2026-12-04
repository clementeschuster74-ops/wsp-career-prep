import { act, render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { DEFAULT_SETUP } from '@/data/mock'
import { startMock } from '@/data/mockRun'
import {
  currentProgress,
  replaceProgress,
  mockById,
  resetProgress,
  saveMock,
} from '@/data/progress'
import { InterviewRunner } from './InterviewRunner'
beforeEach(() => resetProgress())
afterEach(() => vi.unstubAllGlobals())
for (const remove of ['reset', 'replace'] as const) {
  test(`${remove} wins over an in-flight interview score`, async () => {
    const mock = startMock(DEFAULT_SETUP, 'Investment Banking', { drills: {}, starred: {} })
    saveMock(mock)
    let finish!: (value: unknown) => void
    vi.stubGlobal(
      'fetch',
      () =>
        new Promise((resolve) => {
          finish = resolve
        }),
    )
    render(<InterviewRunner id={mock.id} onNew={() => {}} />)
    await userEvent
      .setup()
      .type(screen.getByRole('textbox', { name: 'Your answer' }), 'Synthetic answer{Enter}')
    await waitFor(() => expect(finish).toBeTypeOf('function'))
    act(() => {
      if (remove === 'reset') resetProgress()
      else replaceProgress({ ...currentProgress(), mocks: {} })
    })
    await act(async () => {
      finish({ ok: false })
    })
    expect(mockById(mock.id)).toBeUndefined()
    expect(Object.keys(currentProgress().drills)).toHaveLength(0)
  })
}

test('the answer clock stops while the retained interview is hidden and starts again when it comes back', () => {
  vi.useFakeTimers({ toFake: ['setInterval', 'clearInterval', 'Date'] })
  try {
    const mock = startMock(DEFAULT_SETUP, 'Investment Banking', { drills: {}, starred: {} })
    saveMock(mock)
    const clock = () => screen.queryByRole('timer', { name: 'Time on this answer' })
    const { rerender } = render(<InterviewRunner id={mock.id} onNew={() => {}} />)
    act(() => void vi.advanceTimersByTime(100_000))
    expect(clock()).toHaveTextContent('1:40 / 2:00')

    // Away for an hour: no clock, and no tick left running
    rerender(<InterviewRunner id={mock.id} active={false} onNew={() => {}} />)
    expect(clock()).not.toBeInTheDocument()
    expect(vi.getTimerCount()).toBe(0)
    act(() => void vi.advanceTimersByTime(3_600_000))
    rerender(<InterviewRunner id={mock.id} onNew={() => {}} />)
    expect(clock()).toHaveTextContent('0:00 / 2:00')
  } finally {
    vi.useRealTimers()
  }
})
