import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import App from '@/App'
import { recordSessionConcept, resetProgress } from '@/data/progress'
import { findLesson } from '@/data/sessions'
import { syllabusFor } from '@/data/syllabus'
import { takeCoachRequest } from '@/lib/coachBridge'

beforeEach(() => {
  resetProgress()
  takeCoachRequest()
  window.history.replaceState(null, '', '/coach')
})

const field = () => screen.getByRole('textbox', { name: /message$/ })
const add = (name: string) =>
  within(screen.getByRole('group', { name: 'Add a mode' })).getByRole('button', { name })

test('the start screen is plain Ask: no mode, no voice button, two modes to add', async () => {
  const user = userEvent.setup()
  render(<App />)
  expect(screen.getByRole('heading', { level: 2 })).toHaveTextContent('What can I help you with?')
  expect(field()).toHaveAccessibleName('Ask message')
  expect(field()).toHaveAttribute('placeholder', 'Ask Coach')
  expect(screen.queryByRole('button', { name: /^Remove/ })).not.toBeInTheDocument()
  expect(screen.queryByRole('button', { name: 'Start voice conversation' })).not.toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Send' })).toBeDisabled()
  // + offers the modes, then attaching a question
  await user.click(screen.getByLabelText('Coach actions'))
  const menu = screen.getByLabelText('Coach actions').closest('details')!
  expect(
    within(menu)
      .getAllByRole('button')
      .map((b) => b.textContent),
  ).toEqual(['Study a topic', 'Mock interview', 'Attach a question from the bank'])
})

test('adding a mode changes the copy; ×, or Backspace in an empty field, takes it off', async () => {
  const user = userEvent.setup()
  render(<App />)
  await user.click(add('Study a topic'))
  expect(screen.getByRole('heading', { level: 2 })).toHaveTextContent('What do you want to learn?')
  expect(field()).toHaveAttribute(
    'placeholder',
    'Name a topic, like terminal value or the three statements',
  )
  // The suggestion chips step aside once a mode is added
  expect(screen.queryByRole('group', { name: 'Add a mode' })).not.toBeInTheDocument()
  await user.click(screen.getByRole('button', { name: 'Remove Study' }))
  expect(screen.getByRole('heading', { level: 2 })).toHaveTextContent('What can I help you with?')
  await vi.waitFor(() => expect(field()).toHaveFocus())

  await user.click(add('Mock interview'))
  expect(screen.getByRole('button', { name: 'Remove Mock interview' })).toBeInTheDocument()
  await user.type(field(), 'x{Backspace}')
  expect(screen.getByRole('button', { name: 'Remove Mock interview' })).toBeInTheDocument()
  await user.keyboard('{Backspace}')
  expect(screen.queryByRole('button', { name: 'Remove Mock interview' })).not.toBeInTheDocument()
  expect(field()).toHaveFocus()
})

test('Ask sends the message to the Coach; attaching opens its question chooser', async () => {
  const user = userEvent.setup()
  render(<App />)
  await user.type(field(), 'Why does EBITDA ignore capex?{Enter}')
  expect(window.location.pathname).toBe('/ask')
  expect(takeCoachRequest()).toEqual({ kind: 'ask', text: 'Why does EBITDA ignore capex?' })
  expect(screen.getByRole('navigation', { name: 'Breadcrumb' })).toHaveTextContent(
    /AI Coach\/Ask\s*Chat/,
  )

  await user.click(screen.getByRole('button', { name: 'Back to AI Coach' }))
  await user.click(screen.getByLabelText('Coach actions'))
  await user.click(screen.getByRole('button', { name: 'Attach a question from the bank' }))
  expect(window.location.pathname).toBe('/ask')
  expect(takeCoachRequest()).toEqual({ kind: 'attach' })
})

test('Study searches its page; Enter there opens the best match or says nothing matched', async () => {
  const user = userEvent.setup()
  render(<App />)
  await user.click(add('Study a topic'))
  await user.type(field(), 'terminal value{Enter}')
  expect(window.location.pathname).toBe('/sessions')
  expect(window.location.search).toBe('?q=terminal%20value')
  // Study's page: the chip is already there, and the search lists what matches
  expect(screen.getByRole('button', { name: 'Remove Study' })).toBeInTheDocument()
  const matches = within(screen.getByRole('region', { name: 'Matching sessions' }))
  expect(matches.getAllByRole('button')[0]).toHaveTextContent(/^Terminal Value/)
  await user.click(field())
  await user.keyboard('{Enter}')
  expect(window.location.pathname).toMatch(/^\/sessions\/./)
  expect(screen.getByRole('navigation', { name: 'Breadcrumb' })).toHaveTextContent('Terminal Value')

  await user.click(screen.getByRole('button', { name: 'Back to Study' }))
  await user.type(field(), 'qqqq{Enter}')
  expect(screen.getByRole('status')).toHaveTextContent('No study session matches “qqqq”.')
  // × on Study's page goes back to the start screen, which is Ask again
  await user.click(screen.getByRole('button', { name: 'Remove Study' }))
  expect(window.location.pathname).toBe('/coach')
  expect(screen.getByRole('heading', { level: 2 })).toHaveTextContent('What can I help you with?')
})

test('Mock interview starts setup with the message as the student’s first turn', async () => {
  const user = userEvent.setup()
  render(<App />)
  await user.click(add('Mock interview'))
  await user.type(field(), 'A quick LBO round{Enter}')
  expect(window.location.pathname).toBe('/mock-interviews/new')
  const thread = within(await screen.findByRole('region', { name: 'Set up a mock interview' }))
  expect(await thread.findByText('A quick LBO round')).toBeInTheDocument()
  expect(screen.getByTitle('The mode is set for this conversation')).toHaveTextContent(
    'Mock interview',
  )
})

test('an added mode with nothing typed opens that mode’s page', async () => {
  const user = userEvent.setup()
  render(<App />)
  await user.click(add('Mock interview'))
  await user.click(field())
  await user.keyboard('{Enter}')
  expect(window.location.pathname).toBe('/mock-interviews')
  expect(
    await screen.findByRole('heading', { level: 1, name: 'Practice for the real conversation.' }),
  ).toBeInTheDocument()
})

test('Study’s page: sessions to pick up with where they stand, and finished ones', async () => {
  const user = userEvent.setup()
  const [first, second] = syllabusFor('acc-fs-4')
  recordSessionConcept('acc-fs-4', first.id, 'understood')
  for (const c of syllabusFor('acc-fs-1')) recordSessionConcept('acc-fs-1', c.id, 'understood')
  window.history.replaceState(null, '', '/sessions')
  render(<App />)
  const pick = within(screen.getByRole('region', { name: 'Pick up where you left off' }))
  const row = pick.getByRole('button', { name: new RegExp(findLesson('acc-fs-4')!.lesson.title) })
  expect(row).toHaveTextContent(`Next: ${second.title}`)
  expect(row).toHaveTextContent(`1 of ${syllabusFor('acc-fs-4').length} understood`)
  expect(row).toHaveTextContent('Today')
  const done = within(screen.getByRole('region', { name: 'Finished' }))
  expect(done.getByText(findLesson('acc-fs-1')!.lesson.title)).toBeInTheDocument()
  await user.click(done.getByRole('button', { name: /^Open/ }))
  expect(window.location.pathname).toBe('/sessions/acc-fs-1')
})
