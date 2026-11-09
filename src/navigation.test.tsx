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
    'Home',
    'Questions',
    'AI Coach',
    'Resume Builder',
    'Networking',
    'Applications',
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
  await user.click(nav.getByRole('button', { name: 'Questions' }))
  // The Questions chunk loads on first use, which can take over a second on a busy machine
  await user.click(await screen.findByRole('tab', { name: 'Paper LBO' }, { timeout: 5000 }))
  expect(screen.getByRole('heading', { name: 'Paper LBO' })).toBeInTheDocument()
  expect(nav.getByRole('button', { name: 'Questions' })).toHaveAttribute('aria-current', 'page')
}, 15_000)

it('keeps the Books tab without loading a book module or its data', () => {
  window.history.replaceState(null, '', '/books')
  render(<App />)
  expect(screen.getByRole('heading', { name: 'Books' })).toBeInTheDocument()
  expect(screen.getByText('No books loaded')).toBeInTheDocument()
  expect(screen.queryByTitle('Coach workspace')).not.toBeInTheDocument()
  expect(screen.queryByTitle('Books workspace')).not.toBeInTheDocument()
})

it('keeps the questions outside the role shown through opening a question outside the role and coming back', async () => {
  const user = userEvent.setup()
  // MKT-42 is never asked in Investment Banking interviews
  window.history.replaceState(null, '', '/questions?topic=markets&q=MKT-42&outside=1')
  render(<App />)
  await user.click(
    await screen.findByRole('button', { name: 'Open question MKT-42' }, { timeout: 5000 }),
  )
  expect(window.location.pathname).toBe('/questions/MKT-42')
  expect(new URLSearchParams(window.location.search).get('outside')).toBe('1')
  await user.click(screen.getByRole('button', { name: 'Back to Questions' }))
  await screen.findByRole('button', {
    name: /^Showing questions outside your role too.*Hide them$/,
  })
  expect(window.location.pathname).toBe('/questions')
  expect(window.location.search).toContain('outside=1')
  expect(
    screen.getByText('Not asked for Investment Banking', { selector: '.sr-only' }),
  ).toBeInTheDocument()
}, 15_000)
