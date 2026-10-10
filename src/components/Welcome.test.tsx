import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { expect, test } from 'vitest'
import App from '@/App'
import { setLearner } from '@/lib/learner'
import { Welcome } from './Welcome'

// The app behind it, stood in for by a marker so these stay quick (Progress is checked last).
const open = (path = '/') => {
  window.history.replaceState(null, '', path)
  return render(
    <Welcome>
      <p>In the app</p>
    </Welcome>,
  )
}
const inApp = () => screen.queryByText('In the app')
const saved = () => JSON.parse(localStorage.getItem('learner')!)

test('the first open asks for a name; Continue keeps all of it and enters the app', async () => {
  const user = userEvent.setup()
  open()
  expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent(/^Welcome\.$/)
  expect(inApp()).toBeNull()
  const field = screen.getByRole('textbox', { name: 'What should we call you?' })
  expect(field).toHaveFocus()
  expect(field).toHaveAccessibleDescription('Saved on this device only.')
  const go = screen.getByRole('button', { name: 'Continue' })
  expect(go).toBeDisabled()
  await user.type(field, '   ')
  expect(go).toBeDisabled()
  await user.type(field, 'Mary   Ann {Enter}')
  expect(saved()).toEqual({ name: 'Mary Ann', declined: false })
  expect(inApp()).toBeInTheDocument()
})

test('Skip is remembered: the next session welcomes back without asking', async () => {
  const user = userEvent.setup()
  const { unmount } = open()
  await user.click(screen.getByRole('button', { name: 'Skip' }))
  expect(saved()).toEqual({ name: '', declined: true })
  expect(inApp()).toBeInTheDocument()
  unmount()
  sessionStorage.clear()
  open()
  expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent(/^Welcome back\.$/)
  expect(screen.queryByRole('textbox')).not.toBeInTheDocument()
})

test('a return welcomes back by name; Escape enters, once per session', async () => {
  const user = userEvent.setup()
  setLearner({ name: 'Clemente', declined: false })
  const { unmount } = open('/progress')
  expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent(/^Welcome back, Clemente\.$/)
  expect(screen.getByText('Ready to get started?')).toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Let’s go' })).toHaveFocus()
  await user.keyboard('{Escape}')
  expect(inApp()).toBeInTheDocument()
  // Opening again in the same session goes straight in
  unmount()
  open()
  expect(inApp()).toBeInTheDocument()
})

test('Change name edits it in place; Cancel goes back to the greeting', async () => {
  const user = userEvent.setup()
  setLearner({ name: 'Clemente', declined: false })
  open()
  await user.click(screen.getByRole('button', { name: 'Change name' }))
  const field = screen.getByRole('textbox', { name: 'What should we call you?' })
  expect(field).toHaveValue('Clemente')
  await user.click(screen.getByRole('button', { name: 'Cancel' }))
  expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('Welcome back, Clemente.')
  await user.click(screen.getByRole('button', { name: 'Change name' }))
  await user.clear(screen.getByRole('textbox'))
  await user.type(screen.getByRole('textbox'), 'Clem{Enter}')
  expect(saved().name).toBe('Clem')
  expect(inApp()).toBeInTheDocument()
})

test('deep links skip it', () => {
  open('/questions/ACC-1')
  expect(inApp()).toBeInTheDocument()
  expect(screen.queryByRole('heading', { level: 1 })).not.toBeInTheDocument()
})

test('Progress itself has no greeting or name form', async () => {
  render(<App />)
  expect(
    await screen.findByRole('heading', { level: 1, name: 'Progress' }, { timeout: 3000 }),
  ).toBeInTheDocument()
  expect(screen.queryByRole('textbox', { name: /call you/ })).not.toBeInTheDocument()
  expect(screen.queryByText(/^Welcome/)).not.toBeInTheDocument()
})
