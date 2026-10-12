import { act, render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { DEFAULT_SETUP, startMock } from '@/data/mock'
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
