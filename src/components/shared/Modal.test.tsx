import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { useState } from 'react'
import { Modal } from './Modal'

function Note({ onClose }: { onClose: () => void }) {
  const [text, setText] = useState('')
  return (
    <Modal label="Note" onClose={onClose}>
      <form>
        <textarea aria-label="Note text" value={text} onChange={(e) => setText(e.target.value)} />
      </form>
    </Modal>
  )
}

test('a tap outside closes at once, but asks first once something was typed', async () => {
  const user = userEvent.setup()
  const confirm = vi.spyOn(window, 'confirm').mockReturnValue(false)
  const close = vi.fn()
  render(<Note onClose={close} />)
  const dialog = screen.getByRole('dialog', { name: 'Note' })
  await user.type(screen.getByLabelText('Note text'), 'Half a thought')
  fireEvent.pointerDown(dialog)
  expect(confirm).toHaveBeenCalledTimes(1)
  expect(close).not.toHaveBeenCalled()
  await user.clear(screen.getByLabelText('Note text'))
  fireEvent.pointerDown(dialog)
  expect(confirm).toHaveBeenCalledTimes(1)
  await waitFor(() => expect(close).toHaveBeenCalled())
  confirm.mockRestore()
})

test('a dialog with no form (it saves as you type) closes at once after typing', async () => {
  const user = userEvent.setup()
  const confirm = vi.spyOn(window, 'confirm')
  const close = vi.fn()
  render(
    <Modal label="Autosaved" onClose={close}>
      <textarea aria-label="Text" />
    </Modal>,
  )
  await user.type(screen.getByLabelText('Text'), 'Saved already')
  fireEvent.pointerDown(screen.getByRole('dialog', { name: 'Autosaved' }))
  expect(confirm).not.toHaveBeenCalled()
  await waitFor(() => expect(close).toHaveBeenCalled())
  confirm.mockRestore()
})
