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

test('a typed letter shows in the box and reaches the list, and the box follows what the list sets', async () => {
  const user = userEvent.setup()
  const heard: string[] = []
  function Owner() {
    const [value, setValue] = useState('dcf')
    const set = (v: string) => {
      heard.push(v)
      setValue(v)
    }
    return (
      <>
        <ListSearch value={value} onChange={set} label="Search all questions" />
        <button onClick={() => setValue('lbo')}>Another search</button>
      </>
    )
  }
  render(<Owner />)
  const box = screen.getByRole('searchbox', { name: 'Search all questions' })
  // Opening the page tells the list nothing: it would go back to its first page.
  expect(heard).toEqual([])
  await user.type(box, 'x')
  expect(box).toHaveValue('dcfx')
  expect(heard).toEqual(['dcfx'])
  // Set from outside (a cleared filter, Back), the box shows it, and the same letters typed
  // again are heard again.
  await user.click(screen.getByRole('button', { name: 'Another search' }))
  expect(box).toHaveValue('lbo')
  await user.clear(box)
  await user.type(box, 'dcfx')
  expect(box).toHaveValue('dcfx')
  expect(heard.at(-1)).toBe('dcfx')
})
