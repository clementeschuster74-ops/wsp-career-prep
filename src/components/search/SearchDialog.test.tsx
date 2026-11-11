import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { resetProgress, saveMock } from '@/data/progress'
import { SearchDialog } from './SearchDialog'

vi.mock('@/data/coachChats', () => ({ useCoachChats: () => [] }))
afterEach(() => resetProgress())

test('a mock interview is found by its name, not only by what was said', async () => {
  const user = userEvent.setup()
  saveMock({
    id: 'm1',
    role: 'Investment Banking',
    setup: { mix: 'technical', topics: [], source: 'all', difficulty: 'standard', length: 'quick' },
    startedAt: 1,
    done: false,
    target: 'medium',
    rounds: [{ turns: [], answers: [] }],
  })
  const openMock = vi.fn()
  render(
    <SearchDialog
      onOpenSession={() => {}}
      onOpenConversation={() => {}}
      onOpenMock={openMock}
      onOpenChat={() => {}}
      onClose={() => {}}
    />,
  )
  await user.type(screen.getByRole('combobox'), 'quick round')
  await user.click(screen.getByRole('option', { name: /Technical · Quick round/ }))
  expect(openMock).toHaveBeenCalledWith('m1')
})
