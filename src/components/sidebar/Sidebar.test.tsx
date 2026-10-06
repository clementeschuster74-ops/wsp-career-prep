import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { Sidebar } from './Sidebar'

test('sidebar and history retain their nodes and focus while collapsed descendants become inert', async () => {
  vi.stubGlobal('matchMedia', () => ({ matches: false }))
  const user = userEvent.setup()
  render(<Sidebar page="question-bank" onNavigate={() => {}} onOpen={() => {}} onSearch={() => {}} />)
  const toggle = screen.getByRole('button', { name: 'Collapse sidebar' })
  const content = document.getElementById(toggle.getAttribute('aria-controls')!)!
  const history = screen.getByRole('button', { name: /^Study Sessions\s*0$/ })
  const historyBody = document.getElementById(history.getAttribute('aria-controls')!)!
  await user.click(history)
  expect(history).toHaveFocus()
  expect(historyBody).toHaveAttribute('inert')
  await user.click(toggle)
  expect(screen.getByRole('button', { name: 'Expand sidebar' })).toBe(toggle)
  expect(toggle).toHaveFocus()
  expect(content).toHaveAttribute('inert')
  expect(screen.queryByRole('navigation', { name: 'Main' })).not.toBeInTheDocument()
  await user.keyboard('{Enter}')
  expect(document.getElementById(content.id)).toBe(content)
  expect(content).not.toHaveAttribute('inert')
  expect(screen.getByRole('button', { name: /^Study Sessions\s*0$/ })).toBe(history)
  expect(history).toHaveAttribute('aria-expanded', 'false')
  expect(document.getElementById(historyBody.id)).toBe(historyBody)
  vi.unstubAllGlobals()
})
