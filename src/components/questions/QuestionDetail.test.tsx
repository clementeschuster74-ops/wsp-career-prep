import userEvent from '@testing-library/user-event'
import { cleanup, render, screen, waitFor, within } from '@testing-library/react'
import { chapterOf, questionByNumber } from '@/data/questions'
import { QuestionDetail } from './QuestionDetail'

const renderWith = (lessons?: string[], number = 'ACC-5') => {
  const question = { ...questionByNumber(number)!, lessons }
  render(
    <QuestionDetail
      list={[question]}
      index={0}
      bank={{
        browsing: { scope: 'Accounting', filters: [] },
        topic: 'Accounting',
        listFor: () => [question],
        onSwitch: () => {},
        onBack: () => {},
        onTopic: () => {},
      }}
      chapterOf={chapterOf}
      onGo={() => {}}
      onOpenLesson={() => {}}
    />,
  )
}

// Hidden for now (SHOW_SESSIONS in QuestionDetail).
test.skip('a question covered in one study session says so, singular', () => {
  renderWith()
  expect(screen.getByText('Covered in study session:')).toBeInTheDocument()
  expect(
    screen.getByRole('button', { name: 'Depreciation, Capex & Intangibles' }),
  ).toBeInTheDocument()
})

test.skip('a question covered in several lists each one, plural', () => {
  renderWith(['acc-fs-1'])
  expect(screen.getByText('Covered in study sessions:')).toBeInTheDocument()
  expect(
    screen.getByRole('button', { name: 'Depreciation, Capex & Intangibles' }),
  ).toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'The Three Financial Statements' })).toBeInTheDocument()
})

test('answer reveal keeps its body and focused toggle while hidden content becomes inert', async () => {
  const user = userEvent.setup()
  renderWith()
  const toggle = screen.getByRole('button', { name: 'Reveal answer' })
  const body = document.getElementById(toggle.getAttribute('aria-controls')!)!
  expect(body).toHaveAttribute('inert')
  expect(body).toHaveAttribute('aria-hidden', 'true')
  await user.click(toggle)
  expect(screen.getByRole('button', { name: 'Hide answer' })).toBe(toggle)
  expect(toggle).toHaveFocus()
  expect(body).not.toHaveAttribute('inert')
  await user.keyboard(' ')
  expect(screen.getByRole('button', { name: 'Reveal answer' })).toBe(toggle)
  expect(toggle).toHaveFocus()
  expect(document.getElementById(body.id)).toBe(body)
  expect(body).toHaveAttribute('inert')
  expect(body).toHaveAttribute('aria-hidden', 'true')
  await user.keyboard('{Enter}')
  expect(body).toHaveAttribute('aria-hidden', 'false')
})

const renderList = (onGo = vi.fn(), onTopic = vi.fn()) => {
  const list = [questionByNumber('ACC-5')!, questionByNumber('ACC-6')!]
  render(
    <QuestionDetail
      list={list}
      index={0}
      bank={{
        browsing: { scope: 'Accounting', filters: [] },
        topic: 'Accounting',
        listFor: () => list,
        onSwitch: () => {},
        onBack: () => {},
        onTopic,
      }}
      chapterOf={chapterOf}
      onGo={onGo}
      onOpenLesson={() => {}}
    />,
  )
}

test('a question opens as a study card; the Coach opens only on request, beside it', async () => {
  const user = userEvent.setup()
  const onGo = vi.fn()
  const onTopic = vi.fn()
  renderList(onGo, onTopic)
  // A card, not a drill: nothing asks for an answer until the student chooses to practice
  expect(screen.queryByRole('region', { name: 'Drill' })).not.toBeInTheDocument()
  expect(screen.queryByRole('textbox', { name: 'Message' })).not.toBeInTheDocument()
  // Focus starts on the question, not the page
  expect(screen.getByRole('heading', { level: 1 })).toHaveFocus()
  // The card reads in the order it shows: Reveal, the student's marks (crown, star, triangle),
  // the Coach, then the way through
  const order = [
    'Reveal answer',
    'Mark as mastered',
    'Star question',
    'Mark as weak',
    'Ask Coach about this question',
  ].map((name) => screen.getByRole('button', { name }))
  const practice = order[4]
  for (const [a, b] of order.slice(1).map((b, i) => [order[i], b]))
    expect(a.compareDocumentPosition(b) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy()
  // None of the old extra controls: no answers switch, no separate voice or Discuss buttons
  expect(screen.queryByRole('switch')).not.toBeInTheDocument()
  expect(screen.queryByRole('button', { name: 'Answer out loud' })).not.toBeInTheDocument()
  // The breadcrumb names the topic, its section and the number; the topic links to the topic
  const crumb = within(screen.getByRole('navigation', { name: 'Breadcrumb' }))
  expect(crumb.getByText('ACC-5')).toBeInTheDocument()
  await user.click(crumb.getByRole('button', { name: 'Accounting' }))
  expect(onTopic).toHaveBeenCalledTimes(1)

  // The student's own tags sit by the star, one at most; the card shows no score
  expect(screen.queryByText(/score/i)).not.toBeInTheDocument()
  const mastered = screen.getByRole('button', { name: 'Mark as mastered' })
  const weak = screen.getByRole('button', { name: 'Mark as weak' })
  await user.click(mastered)
  expect(mastered).toHaveAttribute('aria-pressed', 'true')
  await user.click(weak)
  expect(weak).toHaveAttribute('aria-pressed', 'true')
  expect(mastered).toHaveAttribute('aria-pressed', 'false')

  // Previous and Next sit under the card with the position; the full question is in the name
  const steps = within(screen.getByRole('navigation', { name: 'Previous and next question' }))
  expect(steps.getByText('1 of 2')).toBeInTheDocument()
  expect(steps.getByRole('button', { name: 'Back' })).toBeDisabled()
  await user.click(steps.getByRole('button', { name: /^Next question: / }))
  expect(onGo).toHaveBeenCalledWith(1)

  await user.click(practice)
  const panel = within(screen.getByRole('dialog', { name: 'Coach' }))
  expect(panel.getByRole('textbox', { name: 'Message' })).toHaveAttribute(
    'placeholder',
    'Type your answer…',
  )
  // The card and its navigation stay
  expect(screen.getByRole('navigation', { name: 'Previous and next question' })).toBeVisible()
  await user.click(panel.getByRole('button', { name: 'Close Coach' }))
  expect(screen.queryByRole('dialog', { name: 'Coach' })).not.toBeInTheDocument()
  // Closing puts focus back on the button that opened it
  expect(practice).toHaveFocus()
})

test('beside the card on wide screens, the panel is not modal and Escape closes it', async () => {
  vi.stubGlobal('matchMedia', (query: string) => ({
    matches: query === '(min-width: 1024px)',
    addEventListener() {},
    removeEventListener() {},
  }))
  const show = vi.spyOn(HTMLDialogElement.prototype, 'show')
  const user = userEvent.setup()
  renderList()
  await user.click(screen.getByRole('button', { name: 'Ask Coach about this question' }))
  expect(show).toHaveBeenCalled()
  const box = screen.getByRole('textbox', { name: 'Message' })
  await waitFor(() => expect(box).toHaveFocus())
  await user.keyboard('{Escape}')
  expect(screen.queryByRole('dialog', { name: 'Coach' })).not.toBeInTheDocument()
  const ask = screen.getByRole('button', { name: 'Ask Coach about this question' })
  expect(ask).toHaveFocus()
  // Docked, it also closes on Escape from the card
  await user.click(ask)
  screen.getByRole('heading', { level: 1 }).focus()
  await user.keyboard('{Escape}')
  expect(screen.queryByRole('dialog', { name: 'Coach' })).not.toBeInTheDocument()
  await waitFor(() => expect(ask).toHaveFocus())
  show.mockRestore()
  vi.unstubAllGlobals()
})

test('docked, the panel’s left edge resizes it from the keyboard and remembers the width', async () => {
  vi.stubGlobal('matchMedia', (query: string) => ({
    matches: query === '(min-width: 1024px)',
    addEventListener() {},
    removeEventListener() {},
  }))
  const user = userEvent.setup()
  renderList()
  await user.click(screen.getByRole('button', { name: 'Ask Coach about this question' }))
  const panel = screen.getByRole('dialog', { name: 'Coach' })
  const edge = within(panel).getByRole('separator', { name: 'Coach width' })
  edge.focus()
  await user.keyboard('{ArrowLeft}')
  expect(edge).toHaveAttribute('aria-valuenow', '356')
  expect(panel.style.getPropertyValue('--coach-width')).toBe('356px')
  expect(localStorage.getItem('coach-panel-width')).toBe('356')
  // End is the widest (60% of the window), Enter goes back to the default
  await user.keyboard('{End}')
  expect(edge).toHaveAttribute('aria-valuenow', String(Math.round(window.innerWidth * 0.6)))
  await user.keyboard('{Enter}')
  expect(panel.style.getPropertyValue('--coach-width')).toBe('')
  expect(localStorage.getItem('coach-panel-width')).toBeNull()
  vi.unstubAllGlobals()
})

test('the … menu is a keyboard menu: Leave a note, Add to set, then Report a problem', async () => {
  const user = userEvent.setup()
  renderList()
  const more = screen.getByRole('button', { name: 'More actions' })
  more.focus()
  await user.keyboard('{Enter}')
  const menu = within(screen.getByRole('menu', { name: 'More actions' }))
  expect(menu.getByRole('menuitem', { name: 'Leave a note' })).toHaveFocus()
  await user.keyboard('{Escape}')
  await waitFor(() => expect(screen.queryByRole('menu')).not.toBeInTheDocument())
  expect(more).toHaveFocus()
  await user.keyboard('{ArrowDown}')
  await user.keyboard('{ArrowDown}')
  expect(screen.getByRole('menuitem', { name: 'Add to set…' })).toHaveFocus()
  await user.keyboard('{ArrowDown}')
  await user.keyboard('{Enter}')
  expect(screen.getByRole('dialog', { name: 'Report a problem with ACC-5' })).toBeInTheDocument()
})

test('a note is written in its own dialog, then shows with the answer', async () => {
  const user = userEvent.setup()
  renderList()
  await user.click(screen.getByRole('button', { name: 'More actions' }))
  await user.click(screen.getByRole('menuitem', { name: 'Leave a note' }))
  const dialog = within(screen.getByRole('dialog', { name: 'Your note on ACC-5' }))
  await user.type(dialog.getByRole('textbox', { name: 'Note' }), 'Use EBITDA margin')
  await user.click(dialog.getByRole('button', { name: 'Save' }))
  expect(screen.queryByRole('dialog', { name: 'Your note on ACC-5' })).not.toBeInTheDocument()
  await user.click(screen.getByRole('button', { name: 'Reveal answer' }))
  expect(screen.getByRole('region', { name: 'Your note' })).toHaveTextContent('Use EBITDA margin')
  await user.click(screen.getByRole('button', { name: 'More actions' }))
  expect(screen.getByRole('menuitem', { name: 'Edit your note' })).toBeInTheDocument()
})

test('the answer shows its framework and coaching tip; a behavioral one is how to answer', async () => {
  const user = userEvent.setup()
  renderWith(undefined, 'ACC-4')
  await user.click(screen.getByRole('button', { name: 'Reveal answer' }))
  const framework = screen.getByRole('region', { name: 'Answer framework' })
  expect(within(framework).getAllByRole('listitem')).toHaveLength(3)
  expect(within(framework).getAllByRole('listitem')[0]).toHaveTextContent(/^1Income statement/)
  expect(screen.getByRole('region', { name: 'Coaching tip' })).toHaveTextContent(/tax shield/)
  expect(screen.getByRole('button', { name: /^Full answer/ })).toBeInTheDocument()
})

test('a behavioral answer is coaching on how to answer, not an answer to give', () => {
  renderWith(undefined, 'BEH-2')
  expect(screen.getByRole('button', { name: /^How to answer/, hidden: true })).toBeInTheDocument()
  expect(screen.queryByRole('button', { name: /^Full answer/, hidden: true })).toBeNull()
})

test('a drilled question says how the last drill went, with every past attempt one tap away', async () => {
  const user = userEvent.setup()
  const { recordDrill, resetProgress } = await import('@/data/progress')
  resetProgress()
  const id = questionByNumber('ACC-5')!.id
  recordDrill(id, {
    verdict: 'needs-work',
    points: ['missed', 'missed', 'hit'],
    takeaway: 'Missed the tax shield.',
  })
  recordDrill(id, { verdict: 'almost', points: ['hit', 'hit', 'missed'] })
  renderWith()
  // A chip in the card's top row; the one thing to work on is its description
  const top = screen.getByRole('article').firstElementChild as HTMLElement
  const chip = within(top)
    .getByText(/^Almost There/)
    .closest('[aria-describedby]')!
  expect(chip).toHaveAccessibleDescription('One more clean run nails it.')
  await user.click(screen.getByRole('button', { name: 'Reveal answer' }))
  await user.click(screen.getByRole('button', { name: /^2 past attempts/ }))
  const past = within(screen.getByRole('region', { name: 'Past attempts' }))
  const rows = past.getAllByRole('listitem')
  expect(rows).toHaveLength(2)
  // Newest first
  expect(rows[0]).toHaveTextContent('Almost There')
  expect(rows[1]).toHaveTextContent(/Shaky.*Missed the tax shield\./)
  resetProgress()
})

test('the card is one frame: a drilled question adds no row above the actions, only a chip in the top row', async () => {
  const { recordDrill, resetProgress } = await import('@/data/progress')
  resetProgress()
  renderWith(undefined, 'ACC-4')
  const frame = (card: HTMLElement) => ({
    classes: card.className,
    // What sits between the top row and the actions: the scrolling body, and nothing else
    middle: [...card.children].map((c) => c.className.split(' ')[0] || c.tagName),
  })
  const bare = frame(screen.getByRole('article'))
  cleanup()
  recordDrill(questionByNumber('ACC-5')!.id, {
    verdict: 'almost',
    points: ['hit', 'hit', 'missed'],
    takeaway: 'Skipped where the cash comes from.',
  })
  renderWith(undefined, 'ACC-5')
  const card = screen.getByRole('article')
  expect(frame(card)).toEqual(bare)
  const top = card.firstElementChild as HTMLElement
  const chip = within(top)
    .getByText(/^Almost There/)
    .closest('[aria-describedby]')!
  expect(chip).toHaveAccessibleDescription('Skipped where the cash comes from.')
  expect(card.querySelector('.question-body')).not.toHaveTextContent(/last time/)
  // Revealing swaps the body's content, not the frame
  await userEvent.setup().click(screen.getByRole('button', { name: 'Reveal answer' }))
  expect(frame(card)).toEqual(bare)
})
