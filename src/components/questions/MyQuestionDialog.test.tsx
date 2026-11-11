import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { MyQuestionDialog } from './MyQuestionDialog'

const reason =
  'This question couldn’t be saved: this browser’s storage is full. Download a backup, free some space and try again.'
vi.mock('@/data/progress', async (actual) => ({
  ...(await actual<typeof import('@/data/progress')>()),
  saveMine: () => Promise.reject(new Error(reason)),
}))

test('a failed save keeps the dialog open with what was typed and says why', async () => {
  const close = vi.fn(),
    user = userEvent.setup()
  render(<MyQuestionDialog onClose={close} />)
  await user.type(screen.getByLabelText('Question'), 'Synthetic question')
  await user.type(screen.getByLabelText('Answer'), 'Synthetic answer')
  await user.type(screen.getByLabelText('Key points'), 'One point')
  await user.click(screen.getByRole('button', { name: 'Add question' }))
  expect(await screen.findByRole('alert')).toHaveTextContent(reason)
  expect(close).not.toHaveBeenCalled()
  expect(screen.getByLabelText('Question')).toHaveValue('Synthetic question')
  expect(screen.getByLabelText('Key points')).toHaveValue('• One point')
})
