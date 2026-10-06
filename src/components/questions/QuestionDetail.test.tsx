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
