import { act, fireEvent, render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { useState } from 'react'
import { Sidebar } from './Sidebar'
import { Modal } from '@/components/shared/Modal'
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
const CONTROLS = ['New conversation', 'Search', 'Pinned', 'History']
// index.css holds the page still while this matches.
const LOCKED = "body:has(.workspace-modal[open], .app-sidebar[aria-modal='true'])"
beforeEach(() => {
  coach.chats = []
})

test('phone navigation starts collapsed and returns focus after choosing a destination', async () => {
  vi.stubGlobal('matchMedia', (query: string) => ({ matches: query === '(max-width: 900px)' }))
  const user = userEvent.setup()
  const navigate = vi.fn()
  const newConversation = vi.fn()
  render(
    <>
      <Sidebar
        page="coaching"
        onNavigate={navigate}
        {...props}
        onNewConversation={newConversation}
      />
      <main className="app-workspace">Workspace</main>
    </>,
  )
  // A bare three-bar icon: its name says what it does, with no text beside it
  const toggle = screen.getByRole('button', { name: 'Menu' })
  expect(toggle.textContent).toBe('')
  expect(toggle.querySelectorAll('svg path')).toHaveLength(3)
  expect(screen.queryByRole('navigation', { name: 'Main' })).not.toBeInTheDocument()
  // The closed bar offers a new chat, as a chat app's does
  await user.click(screen.getByRole('button', { name: 'New conversation' }))
  expect(newConversation).toHaveBeenCalledOnce()
  await user.click(toggle)
  expect(toggle).toHaveAccessibleName('Close navigation')
  expect(toggle.textContent).toBe('')
  const menu = within(screen.getByRole('dialog', { name: 'Navigation' }))
  expect(screen.getByRole('dialog', { name: 'Navigation' })).toHaveAttribute('aria-modal', 'true')
  // The open menu has a Search row under the links, and no New conversation: the bar's pencil
  // offers it
  expect(menu.getByRole('button', { name: 'Search' })).toHaveAttribute(
    'aria-keyshortcuts',
    'Meta+K',
  )
  expect(menu.queryByRole('button', { name: 'New conversation' })).not.toBeInTheDocument()
  // The page behind it is set aside once the menu has opened, not in the tap that opens it.
  const main = document.querySelector<HTMLElement>('main')!
  expect(main.inert).toBeFalsy()
  await waitFor(() => expect(main.inert).toBe(true))
  expect(document.body.matches(LOCKED)).toBe(true)
  await user.keyboard('{Shift>}{Tab}{/Shift}')
  expect(screen.getByRole('button', { name: 'Demo progress' })).toHaveFocus()
  await user.keyboard('{Tab}')
  expect(toggle).toHaveFocus()
  // Closed over the same page: the page comes back once the close has started, not in the key
  // that closes it.
  fireEvent.keyDown(document.activeElement!, { key: 'Escape' })
  expect(toggle).toHaveFocus()
  expect(toggle).toHaveAttribute('aria-expanded', 'false')
  expect(main.inert).toBe(true)
  await waitFor(() => expect(main.inert).toBe(false))
  expect(document.body.matches(LOCKED)).toBe(false)
  // A page picked from the menu is drawn in the same update: nothing waits.
  const here = location.href
  navigate.mockImplementationOnce(() => history.pushState(null, '', '/elsewhere'))
  await user.click(toggle)
  await waitFor(() => expect(main.inert).toBe(true))
  fireEvent.click(screen.getByRole('button', { name: 'Resume Builder' }))
  expect(main.inert).toBe(false)
  history.replaceState(null, '', here)
  expect(navigate).toHaveBeenCalledWith('resume-builder')
  expect(toggle).toHaveAttribute('aria-expanded', 'false')
  expect(toggle).toHaveFocus()
  expect(screen.queryByRole('navigation', { name: 'Main' })).not.toBeInTheDocument()
  // The logo closes the menu too, and goes to Progress
  await user.click(toggle)
  await user.click(screen.getByRole('button', { name: 'Wall Street Prep, go to Home' }))
  expect(navigate).toHaveBeenLastCalledWith('report-card')
  expect(toggle).toHaveAttribute('aria-expanded', 'false')
  vi.unstubAllGlobals()
})

test('Search from the phone menu closes it, and the page scrolls again once search closes', async () => {
  vi.stubGlobal('matchMedia', (query: string) => ({ matches: query === '(max-width: 900px)' }))
  const user = userEvent.setup()
  const search = vi.fn()
  function Page() {
    const [searching, setSearching] = useState(false)
    return (
      <>
        <Sidebar
          page="question-bank"
          onNavigate={() => {}}
          {...props}
          onSearch={() => {
            search()
            setSearching(true)
          }}
        />
        {searching && (
          <Modal label="Search history" onClose={() => setSearching(false)}>
            <button type="button" data-close>
              Close
            </button>
          </Modal>
        )}
        <main className="app-workspace">Workspace</main>
      </>
    )
  }
  render(<Page />)
  const toggle = screen.getByRole('button', { name: 'Menu' })
  await user.click(toggle)
  await user.click(screen.getByRole('button', { name: 'Search' }))
  expect(search).toHaveBeenCalledOnce()
  expect(toggle).toHaveAttribute('aria-expanded', 'false')
  expect(screen.getByRole('dialog', { name: 'Search history' })).toBeInTheDocument()
  expect(document.body.matches(LOCKED)).toBe(true)
  await user.click(screen.getByRole('button', { name: 'Close' }))
  expect(screen.queryByRole('dialog')).toBeNull()
  expect(document.body.matches(LOCKED)).toBe(false)
  expect(document.body.style.overflow).toBe('')
  expect(toggle).toHaveFocus()
  vi.unstubAllGlobals()
})

test('the phone menu keeps a short history: three pinned, three recent, Search for the rest', async () => {
  vi.stubGlobal('matchMedia', (query: string) => ({ matches: query === '(max-width: 900px)' }))
  coach.chats = Array.from({ length: 10 }, (_, i) => ({
    id: `c${i}`,
    title: `Chat ${i}`,
    at: 100 - i,
    pinned: i < 4,
  }))
  const user = userEvent.setup()
  render(<Sidebar page="question-bank" onNavigate={() => {}} {...props} />)
  await user.click(screen.getByRole('button', { name: 'Menu' }))
  const titles = (name: string) =>
    within(screen.getByRole('region', { name }))
      .getAllByRole('button')
      .filter((b) => !b.hasAttribute('aria-haspopup'))
      .map((b) => b.textContent)
  expect(titles('Pinned')).toEqual(['Chat 0', 'Chat 1', 'Chat 2'])
  expect(titles('History')).toEqual(['Chat 4', 'Chat 5', 'Chat 6'])
  expect(screen.queryByRole('button', { name: 'History' })).toBeNull()
  vi.unstubAllGlobals()
})

test('a chat pinned in the phone menu stays listed and focused, even past the three shown', async () => {
  vi.stubGlobal('matchMedia', (query: string) => ({ matches: query === '(max-width: 900px)' }))
  coach.chats = Array.from({ length: 10 }, (_, i) => ({
    id: `c${i}`,
    title: `Chat ${i}`,
    at: 100 - i,
    pinned: i < 4,
  }))
  const user = userEvent.setup()
  const { rerender } = render(<Sidebar page="question-bank" onNavigate={() => {}} {...props} />)
  await user.click(screen.getByRole('button', { name: 'Menu' }))
  const titles = (name: string) =>
    within(screen.getByRole('region', { name }))
      .getAllByRole('button')
      .filter((b) => !b.hasAttribute('aria-haspopup'))
      .map((b) => b.textContent)
  await user.click(screen.getByRole('button', { name: 'More for Chat 6' }))
  await user.click(screen.getByRole('menuitem', { name: 'Pin' }))
  // The Coach pins it without touching its time: it's older than the three pinned rows shown.
  coach.chats = coach.chats.map((c) => (c.id === 'c6' ? { ...c, pinned: true } : c))
  rerender(<Sidebar page="question-bank" onNavigate={() => {}} {...props} />)
  expect(titles('Pinned')).toEqual(['Chat 0', 'Chat 1', 'Chat 2', 'Chat 6'])
  expect(screen.getByRole('button', { name: 'More for Chat 6' })).toHaveFocus()
  // Closed and opened again, the menu is back to three rows a list: the kept chat doesn't return.
  await user.keyboard('{Escape}')
  await user.click(screen.getByRole('button', { name: 'Menu' }))
  expect(titles('Pinned')).toEqual(['Chat 0', 'Chat 1', 'Chat 2'])
  // Gone altogether (deleted in the Coach), focus stays in the menu, on Search.
  await user.click(screen.getByRole('button', { name: 'More for Chat 0' }))
  await user.click(screen.getByRole('menuitem', { name: 'Unpin' }))
  coach.chats = coach.chats.filter((c) => c.id !== 'c0')
  rerender(<Sidebar page="question-bank" onNavigate={() => {}} {...props} />)
  expect(screen.getByRole('button', { name: 'Search' })).toHaveFocus()
  vi.unstubAllGlobals()
})

test('a wide screen collapses to an icon rail that keeps the chat controls', async () => {
  vi.stubGlobal('matchMedia', () => ({ matches: false }))
  const user = userEvent.setup()
  const newConversation = vi.fn()
  const search = vi.fn()
  render(
    <Sidebar
      page="coaching"
      onNavigate={() => {}}
      {...props}
      onSearch={search}
      onNewConversation={newConversation}
    />,
  )
  const toggle = screen.getByRole('button', { name: 'Collapse sidebar' })
  expect(toggle.textContent).toBe('')
  const footer = document.querySelector('.sidebar-footer')!
  // Open, the rail's four chat controls; Search sits under New conversation with its shortcut
  // hint, and is the only way in: the header beside the logo has no search of its own on a wide
  // screen.
  const open = within(screen.getByRole('group', { name: 'Chats' })).getAllByRole('button')
  expect(open.map((b) => b.querySelector('.sidebar-label')?.textContent)).toEqual(CONTROLS)
  expect(screen.getAllByRole('button', { name: 'Search' })).toEqual([open[1]])
  expect(open[1]).toHaveAttribute('aria-keyshortcuts', 'Meta+K')
  expect(open[1].querySelector('kbd')).toHaveTextContent(/^(⌘K|Ctrl K)$/)
  await user.click(open[1])
  expect(search).toHaveBeenCalledOnce()
  await user.click(toggle)
  expect(screen.getByRole('button', { name: 'Expand sidebar' })).toBe(toggle)
  expect(toggle.querySelectorAll('svg path')).toHaveLength(3)
  expect(toggle).toHaveFocus()
  expect(footer).toHaveAttribute('inert')
  // The rail keeps every destination and chat control, named (its label is the hover/focus
  // tooltip), and marks the current page.
  const rail = screen.getByRole('navigation', { name: 'Main' })
  const current = screen.getByRole('button', { name: 'AI Coach' })
  expect(rail).toContainElement(current)
  expect(current).toHaveAttribute('aria-current', 'page')
  expect(current.querySelector('.sidebar-label')).toHaveTextContent('AI Coach')
  expect(screen.queryByRole('button', { name: /profile and settings$/ })).toBeNull()
  const chats = within(screen.getByRole('group', { name: 'Chats' })).getAllByRole('button')
  expect(chats.map((b) => b.querySelector('.sidebar-label')?.textContent)).toEqual(CONTROLS)
  await user.click(chats[0])
  expect(newConversation).toHaveBeenCalledOnce()
  await user.click(chats[1])
  expect(search).toHaveBeenCalledTimes(2)
  expect(chats[1]).toHaveAttribute('aria-keyshortcuts', 'Meta+K')
  expect(chats[1].querySelector('kbd')).toBeNull()
  await user.click(toggle)
  expect(footer).not.toHaveAttribute('inert')
  vi.unstubAllGlobals()
})

test('the chat controls show on every page, wide and in the rail', async () => {
  vi.stubGlobal('matchMedia', () => ({ matches: false }))
  const user = userEvent.setup()
  const chatButtons = () =>
    within(screen.getByRole('group', { name: 'Chats' }))
      .getAllByRole('button')
      .map((b) => b.querySelector('.sidebar-label')?.textContent)
  const { rerender } = render(<Sidebar page="report-card" onNavigate={() => {}} {...props} />)
  // The same four expanded and in the rail
  expect(chatButtons()).toEqual(CONTROLS)
  await user.click(screen.getByRole('button', { name: 'Collapse sidebar' }))
  expect(chatButtons()).toEqual(CONTROLS)
  rerender(<Sidebar page="coaching" onNavigate={() => {}} {...props} />)
  expect(chatButtons()).toEqual(CONTROLS)
  rerender(<Sidebar page="question-bank" onNavigate={() => {}} {...props} />)
  expect(chatButtons()).toEqual(CONTROLS)
  vi.unstubAllGlobals()
})

test('History lists study sessions, mocks and unpinned chats, newest first, live', async () => {
  vi.stubGlobal('matchMedia', () => ({ matches: false }))
  vi.useFakeTimers({ toFake: ['Date'] })
  resetProgress()
  coach.chats = [
    { id: 't2', title: 'LBO returns', at: 2, pinned: true },
    { id: 't1', title: 'DCF basics', at: 1, pinned: false },
  ]
  const opened = vi.fn()
  const user = userEvent.setup()
  vi.setSystemTime(1_000)
  for (const c of syllabusFor('acc-fs-1')) recordSessionConcept('acc-fs-1', c.id, 'understood')
  vi.setSystemTime(2_000)
  recordSessionConcept('acc-fs-4', syllabusFor('acc-fs-4')[0].id, 'shaky')
  go('/sessions/acc-fs-1')
  render(<Sidebar page="coaching" onNavigate={() => {}} {...props} onOpen={opened} />)
  await user.click(screen.getByRole('button', { name: 'Collapse sidebar' }))
  const trigger = screen.getByRole('button', { name: 'History' })
  expect(trigger).toHaveAttribute('aria-expanded', 'false')
  await user.click(trigger)
  expect(trigger).toHaveAttribute('aria-expanded', 'true')
  const panel = within(screen.getByRole('dialog', { name: 'History' }))
  const titles = (group: string) =>
    within(panel.getByRole('region', { name: group }))
      .getAllByRole('button')
      .map((b) => b.querySelector('.break-words')!.textContent)
  const done = findLesson('acc-fs-1')!.lesson.title
  const started = findLesson('acc-fs-4')!.lesson.title
  // By last activity, not status or book order, each group counted; pinned chats stay in Pinned
  expect(titles('Study sessions')).toEqual([started, done])
  expect(panel.getByRole('heading', { name: /^Study sessions\s*2$/ })).toBeInTheDocument()
  expect(titles('Chats')).toEqual(['DCF basics'])
  expect(panel.queryByRole('region', { name: 'Mock interviews' })).toBeNull()

  // Studying again moves it to the top without a reload; a mock joins its group.
  vi.setSystemTime(3_000)
  act(() => recordSessionConcept('acc-fs-1', syllabusFor('acc-fs-1')[0].id, 'understood'))
  expect(titles('Study sessions')).toEqual([done, started])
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
      rounds: [{ turns: [], answers: [] }],
    }),
  )
  expect(titles('Mock interviews')).toEqual(['Technical · Quick round'])

  // The open session is marked; choosing it opens it, closes the panel and returns focus.
  const open = panel.getByRole('button', { name: new RegExp(`^${done}`) })
  expect(open).toHaveAttribute('aria-current', 'true')
  await user.click(open)
  expect(opened).toHaveBeenCalledWith('acc-fs-1')
  expect(trigger).toHaveAttribute('aria-expanded', 'false')
  expect(trigger).toHaveFocus()
  coach.chats = []
  resetProgress()
  vi.useRealTimers()
  go('/')
  vi.unstubAllGlobals()
})

test('Pinned lists the pinned chats and opens one in Ask', async () => {
  vi.stubGlobal('matchMedia', () => ({ matches: false }))
  const user = userEvent.setup()
  const first = render(<Sidebar page="coaching" onNavigate={() => {}} {...props} />)
  await user.click(screen.getByRole('button', { name: 'Collapse sidebar' }))
  await user.click(screen.getByRole('button', { name: 'Pinned' }))
  expect(
    within(screen.getByRole('dialog', { name: 'Pinned' })).getByText('No pinned chats yet.'),
  ).toBeInTheDocument()
  first.unmount()
  coach.chats = [
    { id: 't2', title: 'LBO returns', at: 2, pinned: true },
    { id: 't1', title: 'DCF basics', at: 1, pinned: false },
  ]
  render(<Sidebar page="coaching" onNavigate={() => {}} {...props} />)
  await user.click(screen.getByRole('button', { name: 'Collapse sidebar' }))
  await user.click(screen.getByRole('button', { name: 'Pinned' }))
  const panel = within(screen.getByRole('dialog', { name: 'Pinned' }))
  expect(
    panel.getAllByRole('button').map((b) => b.querySelector('.break-words')?.textContent),
  ).toEqual(['LBO returns'])
  await user.click(panel.getByRole('button', { name: /^LBO returns/ }))
  expect(window.location.pathname).toBe('/ask')
  expect(takeCoachRequest()).toEqual({ kind: 'thread', id: 't2' })
  coach.chats = []
  go('/')
  vi.unstubAllGlobals()
})

test('expanded, Pinned and History list chats and sessions; a chat’s menu pins it', async () => {
  vi.stubGlobal('matchMedia', () => ({ matches: false }))
  vi.useFakeTimers({ toFake: ['Date'] })
  resetProgress()
  vi.setSystemTime(1_500)
  recordSessionConcept('acc-fs-4', syllabusFor('acc-fs-4')[0].id, 'shaky')
  coach.chats = [
    { id: 't3', title: 'LBO returns', at: 3_000, pinned: true },
    { id: 't2', title: 'DCF basics', at: 2_000, pinned: false },
    ...Array.from({ length: 8 }, (_, i) => ({
      id: `old${i}`,
      title: `Old chat ${i}`,
      at: 100 - i,
      pinned: false,
    })),
  ]
  const search = vi.fn()
  const user = userEvent.setup()
  const { rerender } = render(
    <Sidebar page="coaching" onNavigate={() => {}} {...props} onSearch={search} />,
  )
  // The list titles are labels, not headings: the page's h1 comes first.
  expect(screen.queryByRole('heading')).toBeNull()
  const titles = (name: string) =>
    within(screen.getByRole('region', { name }))
      .getAllByRole('button')
      .filter((b) => !b.hasAttribute('aria-haspopup'))
      .map((b) => b.textContent)
  expect(titles('Pinned')).toEqual(['LBO returns'])
  // Unpinned chats and study sessions together, newest first, eight at most
  expect(titles('History')).toEqual([
    'DCF basics',
    findLesson('acc-fs-4')!.lesson.title,
    ...Array.from({ length: 6 }, (_, i) => `Old chat ${i}`),
  ])
  // Each list sits under its control, which opens the whole list
  expect(within(screen.getByRole('region', { name: 'History' })).getAllByRole('button')[0]).toBe(
    screen.getByRole('button', { name: 'History' }),
  )
  // The "…" menu pins a chat through the Coach; Escape closes the menu alone
  const more = screen.getByRole('button', { name: 'More for DCF basics' })
  await user.click(more)
  expect(screen.getByRole('menuitem', { name: 'Pin' })).toHaveFocus()
  await user.keyboard('{Escape}')
  expect(screen.queryByRole('menu')).toBeNull()
  expect(more).toHaveFocus()
  await user.click(more)
  await user.click(screen.getByRole('menuitem', { name: 'Pin' }))
  expect(takeCoachRequest()).toEqual({ kind: 'pin', id: 't2', pinned: true })
  // Once the Coach moves the chat to Pinned, focus follows it to its new "…" button.
  coach.chats = coach.chats.map((c) => (c.id === 't2' ? { ...c, pinned: true } : c))
  rerender(<Sidebar page="coaching" onNavigate={() => {}} {...props} onSearch={search} />)
  expect(titles('Pinned')).toEqual(['LBO returns', 'DCF basics'])
  expect(screen.getByRole('button', { name: 'More for DCF basics' })).toHaveFocus()
  await user.click(screen.getByRole('button', { name: 'More for LBO returns' }))
  await user.click(screen.getByRole('menuitem', { name: 'Unpin' }))
  expect(takeCoachRequest()).toEqual({ kind: 'pin', id: 't3', pinned: false })
  resetProgress()
  vi.useRealTimers()
  vi.unstubAllGlobals()
})
