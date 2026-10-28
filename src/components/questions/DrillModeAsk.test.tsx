import { fireEvent, render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { chapterOf, questionByNumber } from '@/data/questions'
import { QuestionDetail } from './QuestionDetail'

const speech = vi.hoisted(() => ({ speechSupported: true, voiceSupported: true }))
vi.mock('@/lib/speech', async (actual) => ({
  ...(await actual<typeof import('@/lib/speech')>()),
  get speechSupported() {
    return speech.speechSupported
  },
  get voiceSupported() {
    return speech.voiceSupported
  },
}))

const props = () => {
  const question = questionByNumber('ACC-5')!
  return {
    list: [question],
    index: 0,
    chapterOf,
    onGo: () => {},
    onOpenLesson: () => {},
  }
}
const askCoach = () => screen.getByRole('button', { name: 'Ask Coach about this question' })
const ask = () => screen.queryByRole('dialog', { name: 'How do you want to answer?' })

beforeEach(() => {
  localStorage.clear()
  speech.speechSupported = speech.voiceSupported = true
})

test('the first drill asks once how to answer; closing it is the chat, remembered', async () => {
  const user = userEvent.setup()
  const { unmount } = render(<QuestionDetail {...props()} />)
  await user.click(askCoach())
  expect(ask()).toBeInTheDocument()
  // The title and the two choices: no paragraph explaining them
  expect(within(ask()!).queryByText(/real interview/)).not.toBeInTheDocument()
  expect(
    within(ask()!)
      .getAllByRole('button')
      .map((b) => b.textContent || b.getAttribute('aria-label')),
  ).toEqual(['Close', 'Speak out loud', 'Type in chat'])
  // The default has focus. Escape (a modal dialog's cancel event; jsdom doesn't send one) is chat.
  expect(screen.getByRole('button', { name: 'Type in chat' })).toHaveFocus()
  fireEvent(ask()!, new Event('cancel', { cancelable: true }))
  expect(await screen.findByRole('textbox', { name: 'Message' })).toBeInTheDocument()
  expect(ask()).not.toBeInTheDocument()
  expect(localStorage.getItem('drill-mode')).toBe('chat')
  unmount()

  // Not asked again
  render(<QuestionDetail {...props()} />)
  await user.click(askCoach())
  expect(ask()).not.toBeInTheDocument()
  expect(screen.getByRole('textbox', { name: 'Message' })).toBeInTheDocument()
})

test('picking Speak out loud starts the drill talking', async () => {
  const user = userEvent.setup()
  render(<QuestionDetail {...props()} />)
  await user.click(askCoach())
  await user.click(screen.getByRole('button', { name: 'Speak out loud' }))
  expect(await screen.findByRole('button', { name: 'End voice' })).toBeInTheDocument()
  expect(localStorage.getItem('drill-mode')).toBe('voice')
})

test('a browser that can’t talk is never asked', async () => {
  speech.speechSupported = false
  const user = userEvent.setup()
  render(<QuestionDetail {...props()} />)
  await user.click(askCoach())
  expect(ask()).not.toBeInTheDocument()
  expect(screen.getByRole('textbox', { name: 'Message' })).toBeInTheDocument()
})
