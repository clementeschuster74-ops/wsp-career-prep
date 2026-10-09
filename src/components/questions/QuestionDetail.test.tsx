import userEvent from '@testing-library/user-event'
import { render, screen } from '@testing-library/react'
import { chapterOf, questionByNumber } from '@/data/questions'
import { QuestionDetail } from './QuestionDetail'

const renderWith = (lessons?: string[]) => {
  const question = { ...questionByNumber('ACC-5')!, lessons }
  render(
    <QuestionDetail
      list={[question]}
      index={0}
      browsing={{ scope: 'Accounting', filters: [] }}
      topic="Accounting"
      listFor={() => [question]}
      onSwitch={() => {}}
      chapterOf={chapterOf}
      onGo={() => {}}
      onBack={() => {}}
      onTopic={() => {}}
      onOpenLesson={() => {}}
    />,
  )
}

// Hidden for now (SHOW_SESSIONS in QuestionDetail).
test.skip('a question covered in one study session says so, singular', () => {
  renderWith()
  expect(screen.getByText('Covered in study session:')).toBeInTheDocument()
  expect(
    screen.getByRole('button', { name: 'Depreciation, Capex & Intangibles' }),
  ).toBeInTheDocument()
})

test.skip('a question covered in several lists each one, plural', () => {
  renderWith(['acc-fs-1'])
  expect(screen.getByText('Covered in study sessions:')).toBeInTheDocument()
  expect(
    screen.getByRole('button', { name: 'Depreciation, Capex & Intangibles' }),
  ).toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'The Three Financial Statements' })).toBeInTheDocument()
})

test('answer reveal keeps its body and focused toggle while hidden content becomes inert', async () => {
  const user = userEvent.setup()
  renderWith()
  const toggle = screen.getByRole('button', { name: 'Show answer' })
  const body = document.getElementById(toggle.getAttribute('aria-controls')!)!
  expect(body).toHaveAttribute('inert')
  expect(body).toHaveAttribute('aria-hidden', 'true')
  await user.click(toggle)
  expect(screen.getByRole('button', { name: 'Hide answer' })).toBe(toggle)
  expect(toggle).toHaveFocus()
  expect(body).not.toHaveAttribute('inert')
  await user.keyboard(' ')
  expect(screen.getByRole('button', { name: 'Show answer' })).toBe(toggle)
  expect(toggle).toHaveFocus()
  expect(document.getElementById(body.id)).toBe(body)
  expect(body).toHaveAttribute('inert')
  expect(body).toHaveAttribute('aria-hidden', 'true')
  await user.keyboard('{Enter}')
  expect(body).toHaveAttribute('aria-hidden', 'false')
})

test('a drill takes over the bottom bar: its answer box, not Previous and Next', async () => {
  const user = userEvent.setup()
  const onTopic = vi.fn()
  const list = [questionByNumber('ACC-5')!, questionByNumber('ACC-6')!]
  render(
    <QuestionDetail
      list={list}
      index={0}
      browsing={{ scope: 'Accounting', filters: [] }}
      topic="Accounting"
      listFor={() => list}
      onSwitch={() => {}}
      chapterOf={chapterOf}
      onGo={() => {}}
      onBack={() => {}}
      onTopic={onTopic}
      onOpenLesson={() => {}}
    />,
  )
  const steps = () => screen.queryByRole('navigation', { name: 'Previous and next question' })
  expect(steps()).toBeInTheDocument()
  // Focus starts on the question, not the page
  expect(screen.getByRole('heading', { level: 1 })).toHaveFocus()
  // The answer card reads in the order it shows: Drill, then Show answer, then the switch
  const drill = screen.getByRole('button', { name: 'Drill this question' })
  const show = screen.getByRole('button', { name: 'Show answer' })
  const always = screen.getByRole('switch')
  expect(drill.compareDocumentPosition(show) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy()
  expect(show.compareDocumentPosition(always) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy()
  // The answers switch is labeled on screen, and the topic crumb links to the topic
  expect(screen.getByRole('switch')).toHaveTextContent('Always show answers')
  await user.click(screen.getByRole('button', { name: 'Accounting' }))
  expect(onTopic).toHaveBeenCalledTimes(1)

  await user.click(screen.getByRole('button', { name: 'Drill this question' }))
  expect(steps()).not.toBeInTheDocument()
  expect(screen.getByRole('textbox', { name: 'Message' })).toHaveAttribute(
    'placeholder',
    'Type your answer…',
  )
  await user.click(screen.getAllByRole('button', { name: 'End drill' })[0])
  expect(steps()).toBeInTheDocument()
  // Ending the drill puts focus back on the Drill button
  expect(screen.getByRole('button', { name: 'Drill this question' })).toHaveFocus()
})
