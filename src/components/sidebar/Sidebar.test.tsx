import { act, render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { Sidebar } from './Sidebar'
import { recordSessionConcept, resetProgress, saveMock } from '@/data/progress'
import { findLesson } from '@/data/sessions'
import { syllabusFor } from '@/data/syllabus'
import { navigate as go } from '@/lib/router'
import { takeCoachRequest } from '@/lib/coachBridge'
import type { Chat } from '@/data/coachChats'

// The Coach's chats come from its own database, which jsdom doesn't have.
const coach = vi.hoisted(() => ({ chats: [] as Chat[] }))
vi.mock('@/data/coachChats', () => ({ useCoachChats: () => coach.chats }))

const props = { onOpen: () => {}, onSearch: () => {}, onNewConversation: () => {} }

test('phone navigation starts collapsed and returns focus after choosing a destination', async () => {
  vi.stubGlobal('matchMedia', (query: string) => ({ matches: query === '(max-width: 900px)' }))
  const user = userEvent.setup()
  const navigate = vi.fn()
  const newConversation = vi.fn()
  render(
    <>
      <Sidebar
        page="question-bank"
        onNavigate={navigate}
        {...props}
        onNewConversation={newConversation}
      />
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
  const menu = within(screen.getByRole('dialog', { name: 'Navigation' }))
  expect(screen.getByRole('dialog')).toHaveAttribute('aria-modal', 'true')
  // The full-screen menu carries the history too
  expect(menu.getByRole('button', { name: /^Search history/ })).toBeInTheDocument()
  expect(menu.getByRole('button', { name: /^Study sessions/ })).toBeInTheDocument()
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
  // New conversation closes the menu too
  await user.click(toggle)
  await user.click(screen.getByRole('button', { name: 'New conversation' }))
  expect(newConversation).toHaveBeenCalledOnce()
  expect(toggle).toHaveAttribute('aria-expanded', 'false')
  vi.unstubAllGlobals()
})

test('a wide screen collapses to an icon rail; the history and theme row become inert', async () => {
  vi.stubGlobal('matchMedia', () => ({ matches: false }))
  resetProgress()
  const user = userEvent.setup()
  const newConversation = vi.fn()
  render(
    <Sidebar
      page="question-bank"
      onNavigate={() => {}}
      {...props}
      onNewConversation={newConversation}
    />,
  )
  const toggle = screen.getByRole('button', { name: 'Collapse sidebar' })
  expect(toggle.textContent).toBe('')
  const history = screen.getByRole('button', { name: /^Study sessions\s*0$/ })
  const historyBody = document.getElementById(history.getAttribute('aria-controls')!)!
  const content = history.closest('.sidebar-history')!
  await user.click(history)
  expect(history).toHaveFocus()
  expect(history).toHaveAttribute('aria-expanded', 'false')
  expect(historyBody).toHaveAttribute('inert')
  await user.click(toggle)
  expect(screen.getByRole('button', { name: 'Expand sidebar' })).toBe(toggle)
  expect(toggle.querySelector('svg')).toHaveClass('size-6', 'lucide-menu')
  expect(toggle).toHaveFocus()
  expect(content).toHaveAttribute('inert')
  // The rail keeps every destination, named (its label is the hover/focus tooltip), and marks the
  // current one; New conversation stays in it as an icon button.
  const rail = screen.getByRole('navigation', { name: 'Main' })
  const current = screen.getByRole('button', { name: 'Question Bank' })
  expect(rail).toContainElement(current)
  expect(current).toHaveAttribute('aria-current', 'page')
  expect(current.querySelector('.sidebar-label')).toHaveTextContent('Question Bank')
  expect(screen.queryByRole('switch', { name: 'Dark theme' })).not.toBeInTheDocument()
  const start = screen.getByRole('button', { name: 'New conversation' })
  expect(start.querySelector('.sidebar-label')).toHaveTextContent('New conversation')
  await user.click(start)
  expect(newConversation).toHaveBeenCalledOnce()
  await user.click(toggle)
  expect(content).not.toHaveAttribute('inert')
  expect(screen.getByRole('button', { name: /^Study sessions\s*0$/ })).toBe(history)
  expect(history).toHaveAttribute('aria-expanded', 'false')
  expect(document.getElementById(historyBody.id)).toBe(historyBody)
  vi.unstubAllGlobals()
})

test('the history stays current: newest activity first, live, with the open one marked', async () => {
  vi.stubGlobal('matchMedia', () => ({ matches: false }))
  vi.useFakeTimers({ toFake: ['Date'] })
  resetProgress()
  const opened = vi.fn()
  const user = userEvent.setup()
  vi.setSystemTime(1_000)
  for (const c of syllabusFor('acc-fs-1')) recordSessionConcept('acc-fs-1', c.id, 'understood')
  vi.setSystemTime(2_000)
  recordSessionConcept('acc-fs-4', syllabusFor('acc-fs-4')[0].id, 'shaky')
  go('/sessions/acc-fs-1')
  render(<Sidebar page="coaching" onNavigate={() => {}} {...props} onOpen={opened} />)
  const sidebar = screen.getByRole('complementary')
  const group = (name: RegExp) =>
    document.getElementById(
      within(sidebar).getByRole('button', { name }).getAttribute('aria-controls')!,
    )!
  const titles = () =>
    within(group(/^Study sessions/))
      .getAllByRole('button')
      .map((b) => b.textContent)
  const done = findLesson('acc-fs-1')!.lesson.title
  const started = findLesson('acc-fs-4')!.lesson.title
  expect(within(sidebar).getByRole('button', { name: /^Study sessions\s*2$/ })).toBeInTheDocument()
  // By last activity, not status or book order
  expect(titles()).toEqual([started, done])
  const open = within(group(/^Study sessions/)).getByRole('button', {
    name: new RegExp(`^Complete ?${done}$`),
  })
  expect(open).toHaveAttribute('aria-current', 'true')
  await user.click(open)
  expect(opened).toHaveBeenCalledWith('acc-fs-1')

  // Studying again moves it to the top without a reload; a new session joins the list.
  vi.setSystemTime(3_000)
  act(() => recordSessionConcept('acc-fs-1', syllabusFor('acc-fs-1')[0].id, 'understood'))
  expect(titles()).toEqual([done, started])
  vi.setSystemTime(4_000)
  act(() => recordSessionConcept('acc-fs-3', syllabusFor('acc-fs-3')[0].id, 'shaky'))
  expect(titles()[0]).toBe(findLesson('acc-fs-3')!.lesson.title)
  expect(within(sidebar).getByRole('button', { name: /^Study sessions\s*3$/ })).toBeInTheDocument()

  // Mock interviews too, by the same titles as the AI Coach's lists
  expect(within(group(/^Mock interviews/)).getByText('No mock interviews yet.')).toBeInTheDocument()
  act(() =>
    saveMock({
      id: 'm1',
      role: 'Investment Banking',
      setup: {
        mix: 'technical',
        topics: [],
        source: 'all',
        difficulty: 'mixed',
        length: 'quick',
      },
      startedAt: 4_000,
      done: false,
      target: 'medium',
      rounds: [],
    }),
  )
  expect(
    within(group(/^Mock interviews/)).getByRole('button', {
      name: /^In progress ?Technical · Quick round$/,
    }),
  ).toBeInTheDocument()
  expect(within(group(/^Chats/)).getByText('No chats yet.')).toBeInTheDocument()
  resetProgress()
  vi.useRealTimers()
  go('/')
  vi.unstubAllGlobals()
})

test('Chats lists the Coach’s threads, newest first, and opens one in Ask', async () => {
  vi.stubGlobal('matchMedia', () => ({ matches: false }))
  coach.chats = [
    { id: 't2', title: 'LBO returns', at: 2 },
    { id: 't1', title: 'DCF basics', at: 1 },
  ]
  const user = userEvent.setup()
  render(<Sidebar page="report-card" onNavigate={() => {}} {...props} />)
  const chats = screen.getByRole('button', { name: /^Chats\s*2$/, expanded: true })
  const list = document.getElementById(chats.getAttribute('aria-controls')!)!
  expect(
    within(list)
      .getAllByRole('button')
      .map((b) => b.textContent),
  ).toEqual(['LBO returns', 'DCF basics'])
  await user.click(within(list).getByRole('button', { name: 'DCF basics' }))
  expect(window.location.pathname).toBe('/ask')
  expect(takeCoachRequest()).toEqual({ kind: 'thread', id: 't1' })
  coach.chats = []
  go('/')
  vi.unstubAllGlobals()
})
