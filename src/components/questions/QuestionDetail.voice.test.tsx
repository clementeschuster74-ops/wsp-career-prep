import { render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { chapterOf, questionByNumber } from '@/data/questions'
import { QuestionDetail } from './QuestionDetail'

// A student who picked speaking out loud
vi.mock('@/lib/drillMode', () => ({
  loadDrillMode: () => 'voice',
  saveDrillMode: vi.fn(),
  hasChosenDrillMode: () => true,
}))
// A browser that can talk, so the card offers answering out loud
vi.mock('@/lib/speech', async (actual) => ({
  ...(await actual<typeof import('@/lib/speech')>()),
  speechSupported: true,
  voiceSupported: true,
}))

const props = () => {
  const question = questionByNumber('ACC-5')!
  return {
    list: [question],
    index: 0,
    bank: {
      browsing: { scope: 'Accounting', filters: [] },
      topic: 'Accounting',
      listFor: () => [question],
      onSwitch: () => {},
      onBack: () => {},
      onTopic: () => {},
    },
    chapterOf,
    onGo: () => {},
    onOpenLesson: () => {},
  }
}

test('focus stays in the drill as it starts talking and as it switches to the chat', async () => {
  const user = userEvent.setup()
  render(<QuestionDetail {...props()} />)
  // The drill starts the way they chose to answer: talking
  await user.click(screen.getByRole('button', { name: 'Ask Coach about this question' }))
  await screen.findByRole('button', { name: 'End voice' })
  expect(screen.getByRole('dialog', { name: 'Coach' })).toContainElement(
    document.activeElement as HTMLElement,
  )
  await user.click(screen.getByRole('button', { name: 'End voice' }))
  await waitFor(() => expect(screen.getByRole('textbox', { name: 'Message' })).toHaveFocus())
})

test('opening a drill through navigation does not reuse a saved voice preference', () => {
  render(<QuestionDetail autoDrill {...props()} />)
  expect(screen.getByRole('textbox', { name: 'Message' })).toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Start voice conversation' })).toBeInTheDocument()
  expect(screen.queryByRole('button', { name: 'End voice' })).not.toBeInTheDocument()
})
