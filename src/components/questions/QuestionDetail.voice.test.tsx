import { render, screen } from '@testing-library/react'
import { chapterOf, questionByNumber } from '@/data/questions'
import { QuestionDetail } from './QuestionDetail'

vi.mock('@/lib/drillMode', () => ({ loadDrillMode: () => 'voice', saveDrillMode: vi.fn() }))

test('opening a drill through navigation does not reuse a saved voice preference', () => {
  const question = questionByNumber('ACC-5')!
  render(
    <QuestionDetail
      autoDrill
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
  expect(screen.getByRole('textbox', { name: 'Message' })).toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Start voice conversation' })).toBeInTheDocument()
  expect(
    screen.queryByRole('button', { name: 'End voice and switch to chat' }),
  ).not.toBeInTheDocument()
})
