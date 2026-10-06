import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { FilterMenu } from './FilterControls'

test('keyboard entry, nested navigation and disabled-item skipping preserve focus', async () => {
  const user = userEvent.setup()
  const onToggle = vi.fn()
  render(
    <FilterMenu
      facets={[
        {
          key: 'status',
          label: 'Status',
          icon: null,
          selected: [],
          options: [{ id: 'complete', label: 'Complete' }],
        },
        {
          key: 'difficulty',
          label: 'Difficulty',
          icon: null,
          selected: [],
          options: [{ id: 'easy', label: 'Easy' }],
        },
      ]}
      chips={[]}
      onToggle={onToggle}
      onClear={() => {}}
    />,
  )
  const trigger = screen.getByRole('button', { name: 'Filters' })
  trigger.focus()
  await user.keyboard('{ArrowDown}')
  expect(screen.getByRole('menuitem', { name: 'Status' })).toHaveFocus()
  await user.keyboard('{ArrowUp}')
  expect(screen.getByRole('menuitem', { name: 'Difficulty' })).toHaveFocus()
  await user.keyboard('{ArrowRight}{Enter}')
  expect(onToggle).toHaveBeenCalledWith('difficulty', 'easy')
  await user.keyboard('{Escape}')
  expect(screen.getByRole('menuitem', { name: 'Difficulty' })).toHaveFocus()
  await user.keyboard('{Escape}')
  expect(trigger).toHaveFocus()
  expect(screen.queryByRole('menu')).not.toBeInTheDocument()
})
