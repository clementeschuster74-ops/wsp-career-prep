import { fireEvent, render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { beforeEach, expect, test } from 'vitest'
import App from '@/App'
import { setLearner } from '@/lib/learner'
import { setRole } from '@/lib/role'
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
const heading = () => screen.getByRole('heading', { level: 1 })
const stored = (key: string) => JSON.parse(localStorage.getItem(key)!)

// The shared setup saves a role before each test; a new student has none.
beforeEach(() => localStorage.removeItem('role'))

test('first open: landing, name, role, interview date, then Progress', async () => {
  const user = userEvent.setup()
  open()
  expect(heading()).toHaveTextContent('Welcome to Wall Street Prep Interview Prep.')
  // Escape never skips setup by accident
  await user.keyboard('{Escape}')
  expect(inApp()).toBeNull()
  expect(screen.getByRole('button', { name: /Get started/ })).toHaveFocus()
  await user.keyboard('{Enter}')
  // The first Back returns to the landing
  await user.click(screen.getByRole('button', { name: 'Back' }))
  await user.click(screen.getByRole('button', { name: /Get started/ }))

  const field = screen.getByRole('textbox', { name: 'What should we call you?' })
  expect(field).toHaveFocus()
  expect(field).toHaveAccessibleDescription(/^Saved on this device only\. You can change it/)
  expect(screen.getByText('1 of 3')).toBeInTheDocument()
  const go = screen.getByRole('button', { name: 'Continue' })
  await user.type(field, '   ')
  expect(go).toBeDisabled()
  // Escape keeps the draft and saves nothing
  await user.type(field, 'Mary{Escape}')
  expect(field).toHaveValue('   Mary')
  expect(localStorage.getItem('learner') ?? '').not.toContain('true')
  // 24 characters at most, counting an emoji as one (here, pasted)
  fireEvent.change(field, { target: { value: `${'a'.repeat(23)}👋🏽b` } })
  expect(field).toHaveValue(`${'a'.repeat(23)}👋🏽`)
  await user.clear(field)
  await user.type(field, 'Mary   Ann {Enter}')

  // The role is the app's one role setting, set as it's chosen
  expect(screen.getByText('2 of 3')).toBeInTheDocument()
  expect(screen.getByRole('radio', { name: 'Investment Banking' })).toBeChecked()
  await user.click(screen.getByRole('radio', { name: 'Private Equity' }))
  expect(localStorage.getItem('role')).toBe('Private Equity')
  await user.keyboard('{Enter}')

  // The interview date is the one Progress counts down to
  const date = screen.getByLabelText('When is your interview?')
  expect(date).toHaveFocus()
  fireEvent.change(date, { target: { value: '2099-11-20' } })
  await user.click(screen.getByRole('button', { name: 'Continue' }))
  expect(stored('goals').interviewDate).toBe('2099-11-20')

  expect(heading()).toHaveTextContent('You’re set, Mary Ann.')
  expect(
    screen.getByText('Preparing for Private Equity. Interview on Fri, Nov 20, 2099.'),
  ).toBeInTheDocument()
  expect(stored('learner')).toEqual({ name: 'Mary Ann', declined: false })
  await user.click(screen.getByRole('button', { name: /Go to Progress/ }))
  expect(inApp()).toBeInTheDocument()
})

test('Back returns a step with the answer kept; Skip and Not sure yet are remembered', async () => {
  const user = userEvent.setup()
  const { unmount } = open()
  await user.click(screen.getByRole('button', { name: /Get started/ }))
  await user.type(screen.getByRole('textbox'), 'Sam{Enter}')
  await user.click(screen.getByRole('button', { name: 'Back' }))
  expect(screen.getByRole('textbox')).toHaveValue('Sam')
  await user.click(screen.getByRole('button', { name: 'Skip' }))
  await user.click(screen.getByRole('button', { name: 'Continue' }))
  await user.click(screen.getByRole('button', { name: 'Not sure yet' }))
  expect(heading()).toHaveTextContent(/^You’re set\.$/)
  expect(stored('learner')).toEqual({ name: '', declined: true })
  expect(stored('goals').interviewDate).toBeNull()
  await user.click(screen.getByRole('button', { name: /Go to Progress/ }))
  unmount()
  sessionStorage.clear()
  open()
  expect(heading()).toHaveTextContent(/^Welcome back\.$/)
})

test('setup left before anything is saved starts over; after the role, it is a return', async () => {
  const user = userEvent.setup()
  let page = open()
  await user.click(screen.getByRole('button', { name: /Get started/ }))
  await user.type(screen.getByRole('textbox'), 'Sam{Enter}')
  page.unmount()
  sessionStorage.clear()
  page = open()
  expect(heading()).toHaveTextContent('Welcome to Wall Street Prep Interview Prep.')
  expect(localStorage.getItem('learner') ?? '').not.toContain('Sam')
  await user.click(screen.getByRole('button', { name: /Get started/ }))
  await user.click(screen.getByRole('button', { name: 'Skip' }))
  await user.click(screen.getByRole('radio', { name: 'Sales & Trading' }))
  page.unmount()
  sessionStorage.clear()
  open()
  expect(heading()).toHaveTextContent(/^Welcome back\.$/)
  expect(screen.getByRole('button', { name: 'Add your name' })).toBeInTheDocument()
})

test('someone who used the app before gets a welcome back, not setup', () => {
  localStorage.setItem('question-progress', JSON.stringify({ drills: {} }))
  setRole('Investment Banking')
  open()
  expect(heading()).toHaveTextContent(/^Welcome back\.$/)
  expect(screen.getByRole('button', { name: 'Add your name' })).toBeInTheDocument()
  expect(screen.queryByRole('textbox')).not.toBeInTheDocument()
})

test('a return welcomes back by name; Escape enters, once per tab', async () => {
  const user = userEvent.setup()
  setLearner({ name: 'Clemente', declined: false })
  setRole('Private Equity')
  const { unmount } = open('/progress')
  expect(heading()).toHaveTextContent(/^Welcome back, Clemente\.$/)
  expect(heading().nextElementSibling).toHaveTextContent('Preparing for Private Equity.')
  expect(screen.getByRole('button', { name: /Let’s go/ })).toHaveFocus()
  await user.keyboard('{Escape}')
  expect(inApp()).toBeInTheDocument()
  unmount()
  open()
  expect(inApp()).toBeInTheDocument()
})

test('a return with no role saved asks what they are preparing for first', async () => {
  const user = userEvent.setup()
  setLearner({ name: 'Clemente', declined: false })
  open()
  expect(heading()).toHaveTextContent('What are you preparing for?')
  // Escape doesn't skip the question
  await user.keyboard('{Escape}')
  expect(inApp()).toBeNull()
  await user.click(screen.getByRole('radio', { name: 'Restructuring' }))
  await user.click(screen.getByRole('button', { name: 'Continue' }))
  expect(heading()).toHaveTextContent('Welcome back, Clemente.')
  expect(heading().nextElementSibling).toHaveTextContent('Preparing for Restructuring.')
  expect(localStorage.getItem('role')).toBe('Restructuring')
  expect(screen.getByRole('button', { name: /Let’s go/ })).toHaveFocus()
  // Change role asks again; Escape goes back with focus on it
  await user.click(screen.getByRole('button', { name: 'Change role' }))
  await user.click(screen.getByRole('radio', { name: 'Private Equity' }))
  await user.keyboard('{Escape}')
  expect(heading().nextElementSibling).toHaveTextContent('Preparing for Private Equity.')
  expect(screen.getByRole('button', { name: 'Change role' })).toHaveFocus()
  expect(inApp()).toBeNull()
})

test('Change name edits it on the welcome back; Cancel goes back', async () => {
  const user = userEvent.setup()
  setLearner({ name: 'Clemente', declined: false })
  setRole('Investment Banking')
  open()
  await user.click(screen.getByRole('button', { name: 'Change name' }))
  expect(screen.getByRole('textbox', { name: 'What should we call you?' })).toHaveValue('Clemente')
  await user.click(screen.getByRole('button', { name: 'Cancel' }))
  expect(heading()).toHaveTextContent('Welcome back, Clemente.')
  expect(screen.getByRole('button', { name: 'Change name' })).toHaveFocus()
  // Escape is Cancel here too
  await user.click(screen.getByRole('button', { name: 'Change name' }))
  await user.keyboard('{Escape}')
  expect(screen.getByRole('button', { name: 'Change name' })).toHaveFocus()
  expect(inApp()).toBeNull()
  await user.click(screen.getByRole('button', { name: 'Change name' }))
  await user.clear(screen.getByRole('textbox'))
  await user.type(screen.getByRole('textbox'), 'Clem{Enter}')
  expect(stored('learner').name).toBe('Clem')
  expect(inApp()).toBeInTheDocument()
})

test('deep links, and Progress links with a query, skip it', () => {
  for (const path of ['/questions/ACC-1', '/progress?plan']) {
    const { unmount } = open(path)
    expect(inApp()).toBeInTheDocument()
    unmount()
  }
})

test('a long name steps down and keeps its full stop', () => {
  setLearner({ name: 'Bartholomewwwwwwwwwwwwww', declined: false })
  setRole('Investment Banking')
  open()
  expect(heading()).toHaveTextContent('Welcome back, Bartholomewwwwwwwwwwwwww.')
  expect(heading().className).toContain('clamp(40px')
  expect(screen.getByText('w.')).toHaveClass('whitespace-nowrap')
})

test('Progress greets the student by the name they gave, with no name form of its own', async () => {
  setLearner({ name: 'Ana Ruiz', declined: false })
  render(<App />)
  const greeting = await screen.findByRole(
    'heading',
    { level: 1, name: /^Welcome/ },
    { timeout: 3000 },
  )
  expect(greeting).toHaveTextContent(/^Welcome, Ana$/)
  // Opening on it, focus starts on its greeting
  expect(greeting).toHaveFocus()
  expect(screen.queryByRole('textbox', { name: /call you/ })).not.toBeInTheDocument()
})
