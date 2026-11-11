import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { useEffect, useState } from 'react'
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

test('a field the dialog fills in after opening is not counted as typed', async () => {
  const confirm = vi.spyOn(window, 'confirm')
  const close = vi.fn()
  function Loaded() {
    const [text, setText] = useState('')
    // Filled after opening, as a dialog does once a saved draft loads.
    useEffect(() => void Promise.resolve().then(() => setText('A saved draft')), [])
    return (
      <Modal label="Draft" onClose={close}>
        <form>
          <textarea
            aria-label="Draft text"
            value={text}
            onChange={(e) => setText(e.target.value)}
          />
        </form>
      </Modal>
    )
  }
  render(<Loaded />)
  await screen.findByDisplayValue('A saved draft')
  fireEvent.pointerDown(screen.getByRole('dialog', { name: 'Draft' }))
  expect(confirm).not.toHaveBeenCalled()
  await waitFor(() => expect(close).toHaveBeenCalled())
  confirm.mockRestore()
})

test('a field shown after opening counts from its text before the first edit, not as typed', async () => {
  const user = userEvent.setup()
  const confirm = vi.spyOn(window, 'confirm').mockReturnValue(false)
  const close = vi.fn()
  function Later() {
    const [shown, setShown] = useState(false)
    return (
      <Modal label="Application" onClose={close}>
        <form>
          <button type="button" onClick={() => setShown(true)}>
            Add a link
          </button>
          {shown && <input aria-label="Link" defaultValue="https://example.com" />}
        </form>
      </Modal>
    )
  }
  render(<Later />)
  const dialog = screen.getByRole('dialog', { name: 'Application' })
  await user.click(screen.getByRole('button', { name: 'Add a link' }))
  // Prefilled, never focused: nothing was typed
  fireEvent.pointerDown(dialog)
  expect(confirm).not.toHaveBeenCalled()
  await waitFor(() => expect(close).toHaveBeenCalledTimes(1))
  // Focused, then typed in: it asks
  await user.type(screen.getByLabelText('Link'), '/jobs')
  fireEvent.pointerDown(dialog)
  expect(confirm).toHaveBeenCalledTimes(1)
  expect(close).toHaveBeenCalledTimes(1)
  confirm.mockRestore()
})
