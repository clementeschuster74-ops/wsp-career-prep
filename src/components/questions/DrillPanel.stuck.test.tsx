import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { resetProgress } from '@/data/progress'
import { questionByNumber } from '@/data/questions'
import { DrillPanel } from './DrillPanel'

// No AI here (the test setup fails every server call), so this is the rule-based flow.
test('"I don\'t know": asked again, then a short explanation to say back, then an honest result', async () => {
  resetProgress()
  const question = questionByNumber('ACC-5')!
  const user = userEvent.setup()
  render(<DrillPanel question={question} startMode="chat" onClose={() => {}} />)
  const drill = within(screen.getByRole('region', { name: 'Drill' }))
  const box = drill.getByRole('textbox', { name: 'Message' })

  // The drill opened with one of the question's wordings (picked at random)
  const wordings = [question.q, ...(question.variants ?? [])]
  const first = wordings.find((w) => drill.queryByText(w))!
  expect(first).toBeDefined()

  // First "I don't know": not scored; the question is asked again, in a different wording
  await user.type(box, "I don't know{Enter}")
  const again = await drill.findByText(/^No problem, let’s try that again\./)
  const reasked = again.textContent!.replace(/^No problem, let’s try that again\.\s*/, '')
  expect(wordings).toContain(reasked)
  expect(reasked).not.toBe(first)
  expect(drill.queryByRole('region', { name: 'Drill result' })).not.toBeInTheDocument()

  // Still stuck: a short explanation, then asked to say it back
  await user.type(box, 'no idea{Enter}')
  expect(await drill.findByText(/Now give me the answer in your own words\./)).toBeInTheDocument()

  // Saying it back is scored with no follow-up, and counts as Needs work
  await user.type(
    box,
    'Depreciation lowers net income but is not a cash outflow; the cash went out earlier as capex in investing; its only cash effect is the tax shield.{Enter}',
  )
  const result = within(await drill.findByRole('region', { name: 'Drill result' }))
  expect(result.getByText(/^Shaky/)).toBeInTheDocument()
  // A bulb beside the band carries the rule, as its description
  expect(result.getByText('Needed help').closest('[aria-describedby]')).toHaveAccessibleDescription(
    /needed help on this one, it counts as Shaky/,
  )
  // Saved as Needs work, so Focus Areas can bring it back
  const saved = JSON.parse(localStorage.getItem('question-progress') ?? '{}')
  expect(saved.drills[question.id].verdict).toBe('needs-work')
})
