import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { Applications } from './Applications'

test('a status set on a listed firm is saved, counted and kept when shown alone', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/applications')
  render(<Applications />)
  // More banks starts folded; the main tiers are open
  expect(screen.getByRole('button', { name: /More banks/ })).toHaveAttribute(
    'aria-expanded',
    'false',
  )
  const bulge = within(screen.getByRole('region', { name: 'Bulge Bracket' }))
  await user.selectOptions(bulge.getByRole('combobox', { name: 'Status, Goldman Sachs' }), 'offer')
  expect(JSON.parse(localStorage.getItem('applications')!).items).toMatchObject([
    { firm: 'Goldman Sachs', stage: 'offer' },
  ])
  await user.click(screen.getByRole('tab', { name: /^Offer/ }))
  expect(window.location.search).toBe('?show=offer')
  expect(screen.getAllByRole('region').map((r) => r.getAttribute('aria-label'))).toEqual([
    'Bulge Bracket',
  ])
  // Back to Not applied with nothing else written, the entry goes
  await user.selectOptions(
    screen.getByRole('combobox', { name: 'Status, Goldman Sachs' }),
    'not-applied',
  )
  expect(JSON.parse(localStorage.getItem('applications')!).items).toEqual([])
  expect(screen.getByRole('heading', { name: 'None at Offer yet' })).toBeInTheDocument()
})
