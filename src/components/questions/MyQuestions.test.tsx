import { render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import App from '@/App'
import { resetProgress, saveMine } from '@/data/progress'
import { questionByNumber, questionsByIds } from '@/data/questions'

const main = () => within(screen.getByRole('main'))

test('own questions can sit in a study set beside bank questions', async () => {
  resetProgress()
  const mine = await saveMine({ q: 'Why banks?', a: 'Because.', keyPoints: [], difficulty: 'easy' })
  const bank = questionByNumber('ACC-1')!
  expect(questionsByIds([bank.id, mine.id, 'my-99']).map((x) => x.number)).toEqual([
    'ACC-1',
    'MY-1',
  ])
})

test('own questions: add, list in My questions and their topic, open, edit, delete', async () => {
  resetProgress()
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions')
  render(<App />)
  await user.click(await screen.findByRole('tab', { name: 'My questions' }, { timeout: 10_000 }))
  expect(window.location.search).toBe('?list=mine')
  expect(main().getByText('No questions of your own yet')).toBeInTheDocument()
  // Just the title and the one action: no sentence on what they are for
  expect(main().queryByText(/work like the bank/)).not.toBeInTheDocument()

  // Adding needs a wording and an answer, and says so
  await user.click(main().getByRole('button', { name: 'Add question' }))
  let dialog = within(screen.getByRole('dialog', { name: 'Add a question' }))
  await user.click(dialog.getByRole('button', { name: 'Add question' }))
  expect(dialog.getByLabelText('Question')).toHaveAccessibleDescription('Write the question.')
  expect(dialog.getByLabelText('Question')).toHaveFocus()
  await user.type(dialog.getByLabelText('Question'), 'Walk me through a DCF for a bank')
  await user.type(dialog.getByLabelText('Answer'), 'Use a DDM: equity value from dividends.')
  // Key points are bullets: Enter starts one, Backspace on an empty one takes it away
  await user.type(
    dialog.getByLabelText(/^Key points/),
    'Dividends{Enter}{Backspace}{Enter}Cost of equity',
  )
  expect(dialog.getByLabelText(/^Key points/)).toHaveValue('• Dividends\n• Cost of equity')
  await user.selectOptions(dialog.getByLabelText('Difficulty'), 'hard')
  await user.selectOptions(dialog.getByLabelText(/^Topic/), 'Valuation')
  await user.click(dialog.getByRole('button', { name: 'Add question' }))
  expect(screen.queryByRole('dialog', { name: 'Add a question' })).not.toBeInTheDocument()
  expect(JSON.parse(localStorage.getItem('question-progress')!).mine['my-1'].keyPoints).toEqual([
    'Dividends',
    'Cost of equity',
  ])

  const row = main().getByRole('button', { name: /Walk me through a DCF for a bank/ })
  expect(row).toHaveTextContent('MY-1')
  // The count and the privacy line are gone: the list and the one way to add more
  expect(main().queryByText(/private to you/)).not.toBeInTheDocument()
  expect(main().getByRole('button', { name: 'Add question' })).toBeInTheDocument()

  // It's also in Valuation's list, labeled as theirs
  window.history.replaceState(null, '', '/questions?topic=valuation')
  window.dispatchEvent(new PopStateEvent('popstate'))
  await waitFor(() =>
    expect(
      within(
        main()
          .getByRole('button', { name: /Walk me through a DCF for a bank/ })
          .closest('li')!,
      ).getByText('Yours', { selector: '.sr-only' }),
    ).toBeInTheDocument(),
  )

  // Opened from My questions, it's a normal question card at /questions/MY-1
  window.history.replaceState(null, '', '/questions?list=mine')
  window.dispatchEvent(new PopStateEvent('popstate'))
  await user.click(await main().findByRole('button', { name: 'Open question MY-1' }))
  expect(window.location.pathname).toBe('/questions/MY-1')
  expect(main().getByRole('heading', { level: 1 })).toHaveTextContent(
    'Walk me through a DCF for a bank',
  )

  // Edit and Delete in its … menu, instead of Report a problem
  await user.click(main().getByRole('button', { name: 'More actions' }))
  const menu = within(main().getByRole('menu', { name: 'More actions' }))
  expect(menu.queryByRole('menuitem', { name: 'Report a problem' })).not.toBeInTheDocument()
  await user.click(menu.getByRole('menuitem', { name: 'Edit question' }))
  dialog = within(screen.getByRole('dialog', { name: 'Edit MY-1' }))
  // Saved without their bullets, they come back as bullets; pasted lines become bullets too
  const points = dialog.getByLabelText(/^Key points/)
  expect(points).toHaveValue('• Dividends\n• Cost of equity')
  await user.type(points, '{Enter}')
  await user.paste('- Payout ratio\n* ROE')
  expect(points).toHaveValue('• Dividends\n• Cost of equity\n• Payout ratio\n• ROE')
  await user.clear(dialog.getByLabelText('Question'))
  await user.type(dialog.getByLabelText('Question'), 'Value a bank')
  await user.click(dialog.getByRole('button', { name: 'Save' }))
  expect(main().getByRole('heading', { level: 1 })).toHaveTextContent('Value a bank')

  // Deleting asks first, then goes back to My questions
  await user.click(main().getByRole('button', { name: 'More actions' }))
  await user.click(screen.getByRole('menuitem', { name: 'Delete question' }))
  const confirm = within(screen.getByRole('dialog', { name: 'Delete MY-1?' }))
  await user.click(confirm.getByRole('button', { name: 'Delete' }))
  await waitFor(() => expect(window.location.pathname).toBe('/questions'))
  expect(await main().findByText('No questions of your own yet')).toBeInTheDocument()
}, 30_000)

test('new-question Save stays open until its coordinated write and ignores double submission', async () => {
  const { MyQuestionDialog } = await import('./MyQuestionDialog')
  let commit: (() => void) | undefined
  const request = vi.fn(
    (_name: string, work: () => void) =>
      new Promise<void>((resolve) => {
        commit = () => {
          work()
          resolve()
        }
      }),
  )
  Object.defineProperty(navigator, 'locks', { configurable: true, value: { request } })
  const close = vi.fn(),
    user = userEvent.setup()
  render(<MyQuestionDialog onClose={close} />)
  await user.type(screen.getByLabelText('Question'), 'Synthetic question')
  await user.type(screen.getByLabelText('Answer'), 'Synthetic answer')
  const save = screen.getByRole('button', { name: 'Add question' })
  // Drills score on key points, so one is needed; a typed "-" before a number is a minus, not a bullet.
  await user.click(save)
  expect(screen.getByLabelText('Key points')).toHaveAccessibleDescription(
    /Add at least one key point/,
  )
  expect(request).not.toHaveBeenCalled()
  await user.type(screen.getByLabelText('Key points'), '-5% revenue decline')
  expect(screen.getByLabelText('Key points')).toHaveValue('• -5% revenue decline')
  await user.click(save)
  await user.click(save)
  expect(request).toHaveBeenCalledTimes(1)
  expect(close).not.toHaveBeenCalled()
  expect(screen.getByRole('dialog', { name: 'Add a question' })).toBeInTheDocument()
  commit!()
  await waitFor(() => expect(close).toHaveBeenCalledTimes(1))
  Object.defineProperty(navigator, 'locks', { configurable: true, value: undefined })
})
