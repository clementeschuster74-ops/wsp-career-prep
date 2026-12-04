import { render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import App from '@/App'

// The start page is a file of its own (lib/lazyPage): the first New conversation of a visit finds
// it not yet shown, and the composer still takes the focus once it is.
test('New conversation opens the Coach start ready to type, on its first open too', async () => {
  const user = userEvent.setup()
  render(<App />)
  await user.click(screen.getByRole('button', { name: 'New conversation' }))
  expect(window.location.pathname).toBe('/coach')
  const field = await screen.findByRole('textbox', { name: /message$/ }, { timeout: 8000 })
  await waitFor(() => expect(field).toHaveFocus())

  // Again with the page already here: a fresh composer, focused.
  await user.type(field, 'unsent')
  await user.click(screen.getByRole('button', { name: 'New conversation' }))
  await waitFor(() => expect(screen.getByRole('textbox', { name: /message$/ })).toHaveFocus())
  expect(screen.getByRole('textbox', { name: /message$/ })).toHaveValue('')
})
