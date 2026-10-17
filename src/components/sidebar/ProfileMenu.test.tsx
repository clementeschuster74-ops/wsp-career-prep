import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { ProfileMenu } from './ProfileMenu'

test('Report a problem in the profile opens the app report over the card', async () => {
  const user = userEvent.setup()
  render(<ProfileMenu />)
  await user.click(screen.getByRole('button', { name: /profile and settings$/ }))
  await user.click(screen.getByRole('button', { name: 'Report a problem' }))
  expect(screen.getByRole('heading', { name: 'Report a problem' })).toBeInTheDocument()
  expect(screen.getByRole('textbox', { name: 'What happened?' })).toBeRequired()
  await user.click(screen.getByRole('button', { name: 'Cancel' }))
  expect(await screen.findByRole('dialog', { name: 'Profile and settings' })).toBeInTheDocument()
})
