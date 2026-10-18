import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { ProfileMenu } from './ProfileMenu'

test('Send feedback in the profile opens the feedback form over the card', async () => {
  const user = userEvent.setup()
  render(<ProfileMenu />)
  await user.click(screen.getByRole('button', { name: /profile and settings$/ }))
  await user.click(screen.getByRole('button', { name: 'Send feedback' }))
  expect(screen.getByRole('heading', { name: 'Send feedback' })).toBeInTheDocument()
  expect(screen.getByRole('textbox', { name: 'Your feedback' })).toBeRequired()
  await user.click(screen.getByRole('button', { name: 'Cancel' }))
  expect(await screen.findByRole('dialog', { name: 'Profile and settings' })).toBeInTheDocument()
})
