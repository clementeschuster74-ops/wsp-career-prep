import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { expect, it } from 'vitest'
import App from './App'

it('groups Study, Coach and mocks under one sidebar item and puts Paper LBO in Question Bank', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/coach')
  render(<App />)
  const nav = within(screen.getByRole('navigation', { name: 'Main' }))
  expect(nav.getAllByRole('button').map((button) => button.textContent)).toEqual([
    'Question Bank',
    'AI Coach',
    'Report Card',
    'Resume Builder',
    'Networking',
    'Books',
  ])
  expect(nav.getByRole('button', { name: 'AI Coach' })).toHaveAttribute(
    'aria-current',
    'page',
  )
  const modes = within(screen.getByRole('navigation', { name: 'AI Coach modes' }))
  expect(modes.getAllByRole('button').map((button) => button.textContent)).toEqual([
    'Study', 'Ask Coach', 'Mock Interview',
  ])
  await user.click(modes.getByRole('button', { name: 'Mock Interview' }))
  await user.click(await screen.findByRole('button', { name: 'Start a Mock Interview' }))
  expect(
    await screen.findByRole('textbox', { name: 'Message the coordinator' }),
  ).toBeInTheDocument()
  expect(window.location.pathname).toBe('/mock-interviews/new')
  expect(screen.getByTitle('Coach workspace')).not.toBeVisible()
  await user.click(nav.getByRole('button', { name: 'Question Bank' }))
  await user.click(await screen.findByRole('button', { name: 'Paper LBO' }))
  expect(screen.getByTitle('Paper LBO workspace')).toBeInTheDocument()
  expect(nav.getByRole('button', { name: 'Question Bank' })).toHaveAttribute('aria-current', 'page')
})

it('keeps the Books tab without loading a book module or its data', () => {
  window.history.replaceState(null, '', '/books')
  render(<App />)
  expect(screen.getByRole('heading', { name: 'Books' })).toBeInTheDocument()
  expect(screen.getByText('No books loaded')).toBeInTheDocument()
  expect(screen.queryByTitle('Coach workspace')).not.toBeInTheDocument()
  expect(screen.queryByTitle('Books workspace')).not.toBeInTheDocument()
})
