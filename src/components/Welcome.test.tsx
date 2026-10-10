import { fireEvent, render, screen } from '@testing-library/react'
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
const heading = () => screen.getByRole('heading', { level: 1 })
const stored = (key: string) => JSON.parse(localStorage.getItem(key)!)

test('first open: welcome, name, role, interview date, then Progress', async () => {
  const user = userEvent.setup()
  open()
  expect(heading()).toHaveTextContent('Welcome to WSP Interview Prep.')
  // Escape never skips setup by accident
  await user.keyboard('{Escape}')
  expect(inApp()).toBeNull()
  expect(screen.getByRole('button', { name: /Get started/ })).toHaveFocus()
  await user.keyboard('{Enter}')

  const field = screen.getByRole('textbox', { name: 'What should we call you?' })
  expect(field).toHaveFocus()
  expect(field).toHaveAccessibleDescription('Saved on this device only.')
  expect(screen.getByText('1 of 3')).toBeInTheDocument()
  const go = screen.getByRole('button', { name: 'Continue' })
  await user.type(field, '   ')
  expect(go).toBeDisabled()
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
    screen.getByText(/Preparing for Private Equity\. Interview on Fri, Nov 20\./),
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
  expect(stored('goals') ?? { interviewDate: null }).toMatchObject({ interviewDate: null })
  await user.click(screen.getByRole('button', { name: /Go to Progress/ }))
  unmount()
  sessionStorage.clear()
  open()
  expect(heading()).toHaveTextContent(/^Welcome back\.$/)
})

test('setup left midway starts over next time, keeping the role chosen', async () => {
  const user = userEvent.setup()
  const { unmount } = open()
  await user.click(screen.getByRole('button', { name: /Get started/ }))
  await user.type(screen.getByRole('textbox'), 'Sam{Enter}')
  await user.click(screen.getByRole('radio', { name: 'Sales & Trading' }))
  unmount()
  sessionStorage.clear()
  open()
  expect(heading()).toHaveTextContent('Welcome to WSP Interview Prep.')
  expect(localStorage.getItem('learner') ?? '').not.toContain('Sam')
  await user.click(screen.getByRole('button', { name: /Get started/ }))
  await user.click(screen.getByRole('button', { name: 'Skip' }))
  expect(screen.getByRole('radio', { name: 'Sales & Trading' })).toBeChecked()
})

test('a return welcomes back by name; Escape enters, once per session', async () => {
  const user = userEvent.setup()
  setLearner({ name: 'Clemente', declined: false })
  const { unmount } = open('/progress')
  expect(heading()).toHaveTextContent(/^Welcome back, Clemente\.$/)
  expect(screen.getByText('Ready to get started?')).toBeInTheDocument()
  expect(screen.getByRole('button', { name: /Let’s go/ })).toHaveFocus()
  await user.keyboard('{Escape}')
  expect(inApp()).toBeInTheDocument()
  unmount()
  open()
  expect(inApp()).toBeInTheDocument()
})

test('Change name edits it on the welcome back; Cancel goes back', async () => {
  const user = userEvent.setup()
  setLearner({ name: 'Clemente', declined: false })
  open()
  await user.click(screen.getByRole('button', { name: 'Change name' }))
  expect(screen.getByRole('textbox', { name: 'What should we call you?' })).toHaveValue('Clemente')
  await user.click(screen.getByRole('button', { name: 'Cancel' }))
  expect(heading()).toHaveTextContent('Welcome back, Clemente.')
  await user.click(screen.getByRole('button', { name: 'Change name' }))
  await user.clear(screen.getByRole('textbox'))
  await user.type(screen.getByRole('textbox'), 'Clem{Enter}')
  expect(stored('learner').name).toBe('Clem')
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
