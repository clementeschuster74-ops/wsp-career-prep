import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { hintsFor } from '@/data/drill'
import { resetProgress } from '@/data/progress'
import { questionByNumber } from '@/data/questions'
import { DrillPanel } from './DrillPanel'

const FULL =
  'Depreciation lowers net income but is not a cash outflow; the cash went out earlier as capex in investing; its only cash effect is the tax shield, D&A times the tax rate.{Enter}'
const saved = (id: string) =>
  JSON.parse(localStorage.getItem('question-progress') ?? '{}').drills[id].attempts.at(-1)

// No AI here (the test setup fails every server call), so this is the rule-based flow.
test('hints nudge step by step, then run out, and cap the result at Almost There', async () => {
  resetProgress()
  const question = questionByNumber('ACC-5')!
  const [first, second] = hintsFor(question)
  const user = userEvent.setup()
  render(<DrillPanel question={question} startMode="chat" onClose={() => {}} />)
  const drill = within(screen.getByRole('region', { name: 'Drill' }))
  const hint = drill.getByRole('button', { name: 'Get a hint' })

  await user.click(hint)
  expect(drill.getByText(first)).toBeInTheDocument()
  await user.click(hint)
  expect(drill.getByText(second)).toBeInTheDocument()
  // Asking in words works the same, and isn't scored as an answer
  await user.type(drill.getByRole('textbox', { name: 'Message' }), 'hint{Enter}')
  expect(await drill.findByText(/^That’s all the hints for this one\./)).toBeInTheDocument()

  // A full answer after a hint is Almost There at best
  await user.type(drill.getByRole('textbox', { name: 'Message' }), FULL)
  const result = within(await drill.findByRole('region', { name: 'Drill result' }))
  expect(result.getByText(/^Almost There/)).toBeInTheDocument()
  expect(saved(question.id)).toMatchObject({ hinted: true, verdict: 'almost' })
  expect(drill.queryByRole('button', { name: 'Get a hint' })).not.toBeInTheDocument()
})

test('answering while the answer is on screen counts as helped', async () => {
  resetProgress()
  const question = questionByNumber('ACC-5')!
  const user = userEvent.setup()
  render(<DrillPanel question={question} startMode="chat" answerShown onClose={() => {}} />)
  const drill = within(screen.getByRole('region', { name: 'Drill' }))
  await user.type(drill.getByRole('textbox', { name: 'Message' }), FULL)
  const result = within(await drill.findByRole('region', { name: 'Drill result' }))
  expect(result.getByText(/^Shaky/)).toBeInTheDocument()
  expect(saved(question.id)).toMatchObject({ helped: true, verdict: 'needs-work' })
})
