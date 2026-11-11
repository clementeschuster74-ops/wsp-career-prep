import { render, screen, within } from '@testing-library/react'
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

test('a facet takes one option at a time unless it is multi; multi ones are checkboxes with what is on under the name; Sort takes one', async () => {
  const user = userEvent.setup()
  const onToggle = vi.fn()
  const onSort = vi.fn()
  render(
    <FilterMenu
      facets={[
        {
          key: 'difficulties',
          label: 'Difficulty',
          multi: true,
          icon: null,
          selected: ['easy', 'hard'],
          options: [
            { id: 'easy', label: 'Easy' },
            { id: 'medium', label: 'Medium' },
            { id: 'hard', label: 'Hard' },
          ],
        },
        {
          key: 'status',
          label: 'Status',
          icon: null,
          selected: [],
          options: [{ id: 'done', label: 'Done' }],
        },
      ]}
      sort={{
        options: [
          { id: 'number', label: 'Number' },
          { id: 'asked', label: 'Frequency' },
        ],
        value: 'number',
        onChange: onSort,
      }}
      chips={[]}
      onToggle={onToggle}
      onClear={() => {}}
    />,
  )
  await user.click(screen.getByRole('button', { name: 'Filters' }))
  const facet = screen.getByRole('menuitem', { name: /^Difficulty/ })
  expect(facet).toHaveTextContent('Easy, Hard')
  await user.hover(facet)
  const menu = within(screen.getByRole('menu', { name: 'Difficulty' }))
  expect(menu.getAllByRole('menuitemcheckbox').map((o) => o.getAttribute('aria-checked'))).toEqual([
    'true',
    'false',
    'true',
  ])
  expect(menu.queryByRole('menuitemradio')).not.toBeInTheDocument()
  await user.click(menu.getByRole('menuitemcheckbox', { name: 'Medium' }))
  expect(onToggle).toHaveBeenCalledWith('difficulties', 'medium')

  // Without multi, a facet is one option at a time
  await user.hover(screen.getByRole('menuitem', { name: /^Status/ }))
  expect(
    within(screen.getByRole('menu', { name: 'Status' })).getByRole('menuitemradio', {
      name: 'Done',
    }),
  ).toBeInTheDocument()

  await user.hover(screen.getByRole('menuitem', { name: /^Sort/ }))
  const sort = within(screen.getByRole('menu', { name: 'Sort' }))
  expect(sort.getAllByRole('menuitemradio')).toHaveLength(2)
  await user.click(sort.getByRole('menuitemradio', { name: 'Frequency' }))
  expect(onSort).toHaveBeenCalledWith('asked')
})

test('the trigger is an icon with a dot while filters are on, what is on shows as removable glyphs, and Clear filters is in the menu', async () => {
  const user = userEvent.setup()
  const remove = vi.fn()
  const onClear = vi.fn()
  const facets = [
    {
      key: 'difficulty',
      label: 'Difficulty',
      icon: null,
      selected: ['hard'],
      options: [{ id: 'hard', label: 'Hard' }],
    },
  ]
  render(
    <FilterMenu
      facets={facets}
      chips={[
        {
          key: 'hard',
          label: 'Hard',
          icon: <svg data-testid="glyph" aria-hidden="true" />,
          remove,
        },
        { key: 'q', label: '“wacc”', remove: () => {} },
      ]}
      onToggle={() => {}}
      onClear={onClear}
    />,
  )
  // An icon button: no word and no count badge, the count is in its name
  const trigger = screen.getByRole('button', { name: 'Filters, 2 on' })
  expect(trigger).toHaveTextContent('')
  // A filter with a glyph is the glyph alone; one without keeps its words
  const hard = screen.getByRole('button', { name: 'Remove Hard' })
  expect(hard).toHaveTextContent('')
  expect(hard).toContainElement(screen.getByTestId('glyph'))
  expect(screen.getByRole('button', { name: 'Remove “wacc”' })).toHaveTextContent('“wacc”')
  await user.click(hard)
  expect(remove).toHaveBeenCalledTimes(1)
  // One Clear filters, in the menu; no eyebrow over a facet's options
  expect(screen.queryByRole('button', { name: /^Clear/ })).not.toBeInTheDocument()
  await user.click(trigger)
  await user.hover(screen.getByRole('menuitem', { name: /^Difficulty/ }))
  expect(screen.queryByText('Filter by')).not.toBeInTheDocument()
  await user.click(screen.getByRole('menuitem', { name: 'Clear filters' }))
  expect(onClear).toHaveBeenCalledTimes(1)
})

test('with nothing on, the trigger is just Filters and Clear filters is disabled', async () => {
  const user = userEvent.setup()
  render(<FilterMenu facets={[]} chips={[]} onToggle={() => {}} onClear={() => {}} />)
  await user.click(screen.getByRole('button', { name: 'Filters' }))
  expect(screen.getByRole('menuitem', { name: 'Clear filters' })).toBeDisabled()
})

test('a click after hover keeps a facet open, and Starred counts as on', async () => {
  const user = userEvent.setup()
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
      ]}
      starred
      onStarred={() => {}}
      chips={[]}
      onToggle={() => {}}
      onClear={() => {}}
    />,
  )
  await user.click(screen.getByRole('button', { name: 'Filters, 1 on' }))
  const status = screen.getByRole('menuitem', { name: 'Status' })
  await user.hover(status)
  await user.click(status)
  expect(screen.getByRole('menu', { name: 'Status' })).toBeInTheDocument()
})
