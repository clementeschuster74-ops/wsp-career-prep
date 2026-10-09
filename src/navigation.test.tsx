import { act, render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { expect, it } from 'vitest'
import App from './App'
import { navigate } from './lib/router'

it('groups the AI Coach start screen, Ask, Study and mocks under one sidebar item and puts Paper LBO in Question Bank', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/coach')
  render(<App />)
  const nav = within(screen.getByRole('navigation', { name: 'Main' }))
  expect(nav.getAllByRole('button').map((button) => button.textContent)).toEqual([
    'Progress',
    'Question Bank',
    'AI Coach',
    'Resume Builder',
    'Networking',
    'Books',
  ])
  expect(nav.getByRole('button', { name: 'AI Coach' })).toHaveAttribute('aria-current', 'page')
  // The start screen; Ask, setup and the Coach each keep the item current
  expect(screen.queryByTitle('Coach workspace')).not.toBeInTheDocument()
  for (const path of [
    '/ask',
    '/sessions',
    '/sessions/acc-fs-1',
    '/mock-interviews',
    '/mock-interviews/new',
  ]) {
    act(() => navigate(path))
    expect(await screen.findByRole('navigation', { name: 'Breadcrumb' })).toBeInTheDocument()
    expect(nav.getByRole('button', { name: 'AI Coach' })).toHaveAttribute('aria-current', 'page')
  }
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
