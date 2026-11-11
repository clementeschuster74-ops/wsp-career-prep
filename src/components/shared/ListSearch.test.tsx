import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { useState } from 'react'
import { ListSearch } from './ListSearch'

function Box() {
  const [value, setValue] = useState('dcf')
  return <ListSearch value={value} onChange={setValue} label="Search all questions" />
}

test('Clear search puts focus back in the field, not on the page', async () => {
  const user = userEvent.setup()
  render(<Box />)
  await user.click(screen.getByRole('button', { name: 'Clear search' }))
  expect(screen.getByRole('searchbox', { name: 'Search all questions' })).toHaveFocus()
  expect(screen.queryByRole('button', { name: 'Clear search' })).not.toBeInTheDocument()
})
