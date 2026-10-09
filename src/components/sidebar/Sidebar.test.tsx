import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { Sidebar } from './Sidebar'

test('phone navigation starts collapsed and returns focus after choosing a destination', async () => {
  vi.stubGlobal('matchMedia', (query: string) => ({ matches: query === '(max-width: 900px)' }))
  const user = userEvent.setup()
  const navigate = vi.fn()
  render(
    <>
      <Sidebar page="question-bank" onNavigate={navigate} onOpen={() => {}} onSearch={() => {}} />
      <main className="app-workspace">Workspace</main>
    </>,
  )
  const toggle = screen.getByRole('button', { name: 'Menu' })
  expect(toggle).toHaveTextContent('Menu')
  expect(toggle.querySelector('svg')).toHaveClass('size-6', 'lucide-menu')
  expect(screen.queryByRole('navigation', { name: 'Main' })).not.toBeInTheDocument()
  await user.click(toggle)
  expect(toggle).toHaveAccessibleName('Close navigation')
  expect(toggle).toHaveTextContent('Close')
  expect(screen.getByRole('dialog', { name: 'Navigation' })).toHaveAttribute('aria-modal', 'true')
  expect(document.querySelector<HTMLElement>('main')!.inert).toBe(true)
  expect(document.body.style.overflow).toBe('hidden')
  await user.keyboard('{Shift>}{Tab}{/Shift}')
  expect(screen.getByRole('button', { name: 'Demo progress' })).toHaveFocus()
  await user.keyboard('{Tab}')
  expect(toggle).toHaveFocus()
  await user.keyboard('{Escape}')
  expect(toggle).toHaveFocus()
  expect(toggle).toHaveAttribute('aria-expanded', 'false')
  expect(document.querySelector<HTMLElement>('main')!.inert).toBe(false)
  expect(document.body.style.overflow).toBe('')
  await user.click(toggle)
  await user.click(screen.getByRole('button', { name: 'Resume Builder' }))
  expect(navigate).toHaveBeenCalledWith('resume-builder')
  expect(toggle).toHaveAttribute('aria-expanded', 'false')
  expect(toggle).toHaveFocus()
  expect(screen.queryByRole('navigation', { name: 'Main' })).not.toBeInTheDocument()
  vi.unstubAllGlobals()
})

test('a wide screen collapses to an icon rail; the history and theme row become inert', async () => {
  vi.stubGlobal('matchMedia', () => ({ matches: false }))
  const user = userEvent.setup()
  render(
    <Sidebar page="question-bank" onNavigate={() => {}} onOpen={() => {}} onSearch={() => {}} />,
  )
  const toggle = screen.getByRole('button', { name: 'Collapse sidebar' })
  expect(toggle.textContent).toBe('')
  const content = document.getElementById(toggle.getAttribute('aria-controls')!)!
  const history = screen.getByRole('button', { name: /^Study Sessions\s*0$/ })
  const historyBody = document.getElementById(history.getAttribute('aria-controls')!)!
  await user.click(history)
  expect(history).toHaveFocus()
  expect(historyBody).toHaveAttribute('inert')
  await user.click(toggle)
  expect(screen.getByRole('button', { name: 'Expand sidebar' })).toBe(toggle)
  expect(toggle.querySelector('svg')).toHaveClass('size-6', 'lucide-menu')
  expect(toggle).toHaveFocus()
  expect(content).toHaveAttribute('inert')
  // The rail keeps every destination, named (its label is the hover/focus tooltip), and marks the
  // current one.
  const rail = screen.getByRole('navigation', { name: 'Main' })
  const current = screen.getByRole('button', { name: 'Question Bank' })
  expect(rail).toContainElement(current)
  expect(current).toHaveAttribute('aria-current', 'page')
  expect(current.querySelector('.sidebar-label')).toHaveTextContent('Question Bank')
  expect(screen.queryByRole('switch', { name: 'Dark theme' })).not.toBeInTheDocument()
  await user.keyboard('{Enter}')
  expect(document.getElementById(content.id)).toBe(content)
  expect(content).not.toHaveAttribute('inert')
  expect(screen.getByRole('button', { name: /^Study Sessions\s*0$/ })).toBe(history)
  expect(history).toHaveAttribute('aria-expanded', 'false')
  expect(document.getElementById(historyBody.id)).toBe(historyBody)
  vi.unstubAllGlobals()
})
