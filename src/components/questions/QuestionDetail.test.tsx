import userEvent from '@testing-library/user-event'
import { render, screen, waitFor, within } from '@testing-library/react'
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

const renderList = (onGo = vi.fn(), onTopic = vi.fn()) => {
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
      onGo={onGo}
      onBack={() => {}}
      onTopic={onTopic}
      onOpenLesson={() => {}}
    />,
  )
}

test('a question opens as a study card; the Coach opens only on request, beside it', async () => {
  const user = userEvent.setup()
  const onGo = vi.fn()
  const onTopic = vi.fn()
  renderList(onGo, onTopic)
  // A card, not a drill: nothing asks for an answer until the student chooses to practice
  expect(screen.queryByRole('region', { name: 'Drill' })).not.toBeInTheDocument()
  expect(screen.queryByRole('textbox', { name: 'Message' })).not.toBeInTheDocument()
  // Focus starts on the question, not the page
  expect(screen.getByRole('heading', { level: 1 })).toHaveFocus()
  // The card reads in the order it shows: Show answer, the switch, then practice
  const show = screen.getByRole('button', { name: 'Show answer' })
  const always = screen.getByRole('switch')
  const practice = screen.getByRole('button', { name: 'Practice with Coach' })
  expect(show.compareDocumentPosition(always) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy()
  expect(always.compareDocumentPosition(practice) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy()
  // The answers switch is labeled on screen, and the topic crumb links to the topic
  expect(always).toHaveTextContent('Always show answers')
  await user.click(screen.getByRole('button', { name: 'Accounting' }))
  expect(onTopic).toHaveBeenCalledTimes(1)

  // The student's own tags sit by the star, one at most; the score stays read-only
  expect(screen.getByText('Not yet scored')).toBeInTheDocument()
  const mastered = screen.getByRole('button', { name: 'Mark as mastered' })
  const weak = screen.getByRole('button', { name: 'Mark as weak' })
  await user.click(mastered)
  expect(mastered).toHaveAttribute('aria-pressed', 'true')
  await user.click(weak)
  expect(weak).toHaveAttribute('aria-pressed', 'true')
  expect(mastered).toHaveAttribute('aria-pressed', 'false')

  // Previous and Next sit under the card with the position; the full question is in the name
  const steps = within(screen.getByRole('navigation', { name: 'Previous and next question' }))
  expect(steps.getByText('1 of 2')).toBeInTheDocument()
  expect(steps.getByRole('button', { name: 'Previous question' })).toBeDisabled()
  await user.click(steps.getByRole('button', { name: /^Next question: / }))
  expect(onGo).toHaveBeenCalledWith(1)

  await user.click(practice)
  const panel = within(screen.getByRole('dialog', { name: 'Practice with Coach' }))
  expect(panel.getByRole('textbox', { name: 'Message' })).toHaveAttribute(
    'placeholder',
    'Type your answer…',
  )
  // The card and its navigation stay
  expect(screen.getByRole('navigation', { name: 'Previous and next question' })).toBeVisible()
  await user.click(panel.getByRole('button', { name: 'Close practice' }))
  expect(screen.queryByRole('dialog', { name: 'Practice with Coach' })).not.toBeInTheDocument()
  // Closing puts focus back on the button that opened it
  expect(practice).toHaveFocus()
})

test('beside the card on wide screens, the panel is not modal and Escape closes it', async () => {
  vi.stubGlobal('matchMedia', (query: string) => ({
    matches: query === '(min-width: 1024px)',
    addEventListener() {},
    removeEventListener() {},
  }))
  const show = vi.spyOn(HTMLDialogElement.prototype, 'show')
  const user = userEvent.setup()
  renderList()
  await user.click(screen.getByRole('button', { name: 'Practice with Coach' }))
  expect(show).toHaveBeenCalled()
  const box = screen.getByRole('textbox', { name: 'Message' })
  await waitFor(() => expect(box).toHaveFocus())
  await user.keyboard('{Escape}')
  expect(screen.queryByRole('dialog', { name: 'Practice with Coach' })).not.toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Practice with Coach' })).toHaveFocus()
  show.mockRestore()
  vi.unstubAllGlobals()
})
