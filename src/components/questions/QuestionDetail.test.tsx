import userEvent from '@testing-library/user-event'
import { act, cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react'
import { DIFFICULTIES, chapterOf, questionByNumber } from '@/data/questions'
import { findLesson } from '@/data/sessions'
import { useState } from 'react'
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

test('Space and Enter on an answer row open it, not hide the answer; arrows step through the list', async () => {
  const user = userEvent.setup()
  const onGo = vi.fn()
  const [a, b] = [questionByNumber('ACC-78')!, questionByNumber('ACC-79')!]
  render(
    <QuestionDetail
      list={[a, b]}
      index={0}
      chapterOf={chapterOf}
      onGo={onGo}
      onOpenLesson={() => {}}
    />,
  )
  await user.click(screen.getByRole('button', { name: 'Reveal answer' }))
  const row = screen.getByRole('button', { name: 'Full answer' })
  row.focus()
  await user.keyboard(' ')
  expect(row).toHaveAttribute('aria-expanded', 'true')
  await user.keyboard('{Enter}')
  expect(row).toHaveAttribute('aria-expanded', 'false')
  expect(screen.getByRole('button', { name: 'Hide answer' })).toBeInTheDocument()
  expect(onGo).not.toHaveBeenCalled()
  await user.click(screen.getByRole('heading', { level: 1 }))
  await user.keyboard('{Meta>}{ArrowRight}{/Meta}')
  expect(onGo).not.toHaveBeenCalled()
  await user.keyboard('{ArrowRight}')
  expect(onGo).toHaveBeenCalledWith(1)
})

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
  // The breadcrumb is the topic and the number (not the section, which would only crowd it); the
  // topic links to the topic
  const crumb = within(screen.getByRole('navigation', { name: 'Breadcrumb' }))
  expect(crumb.getByText('ACC-5')).toBeInTheDocument()
  expect(crumb.queryByText(findLesson(questionByNumber('ACC-5')!.lesson)!.section.title)).toBeNull()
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

  // Previous and Next are two round arrows around the bare position; the question each goes to
  // is in its name. The card's side edges are no longer buttons too.
  const steps = within(screen.getByRole('navigation', { name: 'Previous and next question' }))
  expect(steps.getByText('1 of 2')).toBeInTheDocument()
  expect(steps.getByRole('button', { name: 'Back' })).toBeDisabled()
  expect(steps.getByRole('button', { name: /^Next question: / })).toHaveTextContent('')
  expect(document.querySelector('.question-edge')).toBeNull()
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

test('the … menu is a keyboard menu: Add note, Add to set, then Report a problem', async () => {
  const user = userEvent.setup()
  renderList()
  const more = screen.getByRole('button', { name: 'More actions' })
  more.focus()
  await user.keyboard('{Enter}')
  const menu = within(screen.getByRole('menu', { name: 'More actions' }))
  expect(menu.getByRole('menuitem', { name: 'Add note' })).toHaveFocus()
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

describe('the note', () => {
  const user = () => userEvent.setup()
  beforeEach(async () => {
    const { resetProgress } = await import('@/data/progress')
    resetProgress()
  })
  const open = async (u: ReturnType<typeof user>, name = 'Add note') => {
    await u.click(screen.getByRole('button', { name: 'More actions' }))
    await u.click(screen.getByRole('menuitem', { name }))
    return screen.getByRole('dialog', { name: 'Note on ACC-5' })
  }
  // A browser's Escape on a modal dialog is its cancel event (jsdom doesn't send one)
  const escape = () =>
    fireEvent(
      screen.getByRole('dialog', { name: 'Note on ACC-5' }),
      new Event('cancel', { cancelable: true }),
    )
  const saved = async () => (await import('@/data/progress')).noteOf(questionByNumber('ACC-5')!.id)

  test('opens in a panel on the question, with its number and text, focused on the field', async () => {
    const u = user()
    renderList()
    const panel = within(await open(u))
    expect(panel.getByRole('textbox', { name: 'Note' })).toHaveFocus()
    expect(panel.getByText('ACC-5')).toBeInTheDocument()
    // The question is on the card behind it, so the panel doesn't repeat it; one sentence of privacy
    expect(panel.queryByText(questionByNumber('ACC-5')!.q)).not.toBeInTheDocument()
    expect(panel.getByRole('textbox', { name: 'Note' })).not.toHaveAttribute('placeholder')
    expect(panel.getByText(/sent to the AI Coach with your answer/)).toBeInTheDocument()
    // Saved as you type: no buttons for it
    expect(panel.queryByRole('button', { name: /^(Save|Cancel)$/ })).not.toBeInTheDocument()
    expect(panel.queryByRole('button', { name: 'Delete note' })).not.toBeInTheDocument()
  })

  test('autosaves after a pause, says so, and Escape closes it back on the menu button', async () => {
    const u = user()
    renderList()
    const panel = within(await open(u))
    await u.type(panel.getByRole('textbox', { name: 'Note' }), 'Use EBITDA margin')
    expect(await saved()).toBeUndefined()
    expect(panel.getByRole('status')).toHaveTextContent('')
    // The pause is 400ms
    await waitFor(async () => expect(await saved()).toBe('Use EBITDA margin'), { timeout: 2000 })
    // A check, for screen readers "Saved"
    expect(panel.getByRole('status')).toHaveTextContent('Saved')
    expect(panel.getByRole('status').querySelector('svg')).toBeInTheDocument()
    // What is typed in the last moments is kept when it closes
    await u.type(panel.getByRole('textbox', { name: 'Note' }), '!')
    escape()
    await waitFor(() =>
      expect(screen.queryByRole('dialog', { name: 'Note on ACC-5' })).not.toBeInTheDocument(),
    )
    expect(await saved()).toBe('Use EBITDA margin!')
    expect(screen.getByRole('button', { name: 'More actions' })).toHaveFocus()
    // The note is the chip's, not a view of the answer; the menu offers to edit it
    await u.click(screen.getByRole('button', { name: 'Reveal answer' }))
    expect(screen.queryByRole('tab', { name: 'Your note' })).not.toBeInTheDocument()
    expect(screen.queryByRole('region', { name: 'Your note' })).not.toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'Edit note' })).toBeInTheDocument()
    await u.click(screen.getByRole('button', { name: 'More actions' }))
    expect(screen.getByRole('menuitem', { name: 'Edit note' })).toBeInTheDocument()
  })

  test('a note shows as a chip in the top row, previewing its first line, without changing the card', async () => {
    const { setNote } = await import('@/data/progress')
    const u = user()
    renderList()
    const card = screen.getByRole('article')
    const frame = () => [card.className, ...[...card.children].map((c) => c.className)]
    const before = frame()
    expect(screen.queryByRole('button', { name: 'Edit note' })).not.toBeInTheDocument()
    act(() => setNote(questionByNumber('ACC-5')!.id, 'First line\nSecond line'))
    const chip = within(card.firstElementChild as HTMLElement).getByRole('button', {
      name: 'Edit note',
    })
    expect(chip).toHaveAccessibleDescription('First line')
    expect(frame()).toEqual(before)
    // It opens the same panel, with the note in it
    await u.click(chip)
    const panel = within(screen.getByRole('dialog', { name: 'Note on ACC-5' }))
    expect(panel.getByRole('textbox', { name: 'Note' })).toHaveValue('First line\nSecond line')
    // Delete note clears it, and the chip goes
    await u.click(panel.getByRole('button', { name: 'Delete note' }))
    expect(await saved()).toBeUndefined()
    expect(panel.getByRole('textbox', { name: 'Note' })).toHaveValue('')
    expect(panel.queryByRole('button', { name: 'Delete note' })).not.toBeInTheDocument()
    escape()
    await waitFor(() => expect(screen.queryByRole('button', { name: 'Edit note' })).toBeNull())
  })

  test('says Not saved when the browser’s storage rejects the note', async () => {
    const { resetProgress } = await import('@/data/progress')
    vi.spyOn(console, 'warn').mockImplementation(() => {})
    const write = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new DOMException('full', 'QuotaExceededError')
    })
    const u = user()
    renderList()
    const panel = within(await open(u))
    await u.type(panel.getByRole('textbox', { name: 'Note' }), 'Use EBITDA margin')
    await waitFor(() => expect(panel.getByRole('status')).toHaveTextContent('Not saved'), {
      timeout: 2000,
    })
    expect(panel.getByRole('status').querySelector('svg')).not.toBeInTheDocument()
    // A write that works again says Saved
    write.mockRestore()
    act(() => resetProgress())
    await u.type(panel.getByRole('textbox', { name: 'Note' }), '!')
    await waitFor(() => expect(panel.getByRole('status')).toHaveTextContent(/^Saved$/), {
      timeout: 2000,
    })
  })
})

test('a question visited again opens with its answer hidden', async () => {
  const user = userEvent.setup()
  const [a, b] = [questionByNumber('ACC-1')!, questionByNumber('ACC-5')!]
  function Steps() {
    const [index, setIndex] = useState(0)
    return (
      <QuestionDetail
        list={[a, b]}
        index={index}
        chapterOf={chapterOf}
        onGo={setIndex}
        onOpenLesson={() => {}}
      />
    )
  }
  render(<Steps />)
  const toggle = () => screen.getByRole('button', { name: /^(Reveal|Hide) answer$/ })
  await user.click(toggle())
  expect(toggle()).toHaveAttribute('aria-expanded', 'true')
  await user.click(screen.getByRole('button', { name: `Next question: ${b.q}` }))
  expect(toggle()).toHaveAttribute('aria-expanded', 'false')
  await user.click(screen.getByRole('button', { name: `Back to the previous question: ${a.q}` }))
  expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent(a.q)
  expect(toggle()).toHaveAttribute('aria-expanded', 'false')
})

test('the answer is key points and the coaching tip, then the full answer and how to structure it, each open on its own', async () => {
  const user = userEvent.setup()
  renderWith(undefined, 'ACC-4')
  await user.click(screen.getByRole('button', { name: 'Reveal answer' }))
  expect(screen.getByRole('region', { name: 'Key points to remember' })).toBeVisible()
  expect(screen.getByRole('region', { name: 'Coaching tip' })).toHaveTextContent(/tax shield/)
  // Closed to start: a row each, with no tabs
  expect(screen.queryByRole('tab')).not.toBeInTheDocument()
  const full = screen.getByRole('button', { name: 'Full answer' })
  const how = screen.getByRole('button', { name: 'How to structure it' })
  expect(full).toHaveAttribute('aria-expanded', 'false')
  expect(how).toHaveAttribute('aria-expanded', 'false')
  expect(screen.queryByRole('region', { name: 'Answer framework' })).not.toBeInTheDocument()
  // Both can be open at once, beside the key points
  await user.click(how)
  await user.click(full)
  const framework = screen.getByRole('region', { name: 'Answer framework' })
  expect(within(framework).getAllByRole('listitem')).toHaveLength(3)
  expect(within(framework).getAllByRole('listitem')[0]).toHaveTextContent(/^1Income statement/)
  expect(screen.getByRole('region', { name: 'Ideal answer' })).toBeInTheDocument()
  expect(screen.getByRole('region', { name: 'Key points to remember' })).toBeVisible()
  expect(document.getElementById(full.getAttribute('aria-controls')!)).toContainElement(
    screen.getByRole('region', { name: 'Ideal answer' }),
  )
  // Each closes without the other
  await user.click(how)
  expect(screen.queryByRole('region', { name: 'Answer framework' })).not.toBeInTheDocument()
  expect(screen.getByRole('region', { name: 'Ideal answer' })).toBeInTheDocument()
})

test('the marks, Ask Coach and More are silver until in use; a set mark takes its own color', async () => {
  const user = userEvent.setup()
  const { resetProgress } = await import('@/data/progress')
  resetProgress()
  renderWith()
  const icon = (name: string) => screen.getByRole('button', { name }).querySelector('svg')!
  const marks = ['Mark as mastered', 'Star question', 'Mark as weak']
  for (const name of marks) expect(icon(name)).toHaveClass('mark-silver')
  expect(document.getElementById('mark-silver')).toBeInTheDocument()
  expect(icon('Ask Coach about this question')).toHaveClass('mark-silver')
  expect(icon('More actions')).toHaveClass('mark-silver')
  await user.click(screen.getByRole('button', { name: 'Mark as mastered' }))
  expect(icon('Mark as mastered')).not.toHaveClass('mark-silver')
  expect(screen.getByRole('button', { name: 'Mark as mastered' })).toHaveClass('text-mark-mastered')
  await user.click(screen.getByRole('button', { name: 'Star question' }))
  expect(icon('Unstar question')).not.toHaveClass('mark-silver')
  expect(icon('Mark as weak')).toHaveClass('mark-silver')
  resetProgress()
})

test('which parts are open is kept on this device and carries to the next question', async () => {
  const user = userEvent.setup()
  const list = [questionByNumber('ACC-4')!, questionByNumber('ACC-5')!]
  const view = (index: number) => (
    <QuestionDetail
      list={list}
      index={index}
      chapterOf={chapterOf}
      onGo={() => {}}
      onOpenLesson={() => {}}
    />
  )
  const { rerender, unmount } = render(view(0))
  await user.click(screen.getByRole('button', { name: 'Reveal answer' }))
  await user.click(screen.getByRole('button', { name: 'Full answer' }))
  expect(JSON.parse(localStorage.getItem('answerOpen')!)).toEqual({ full: true })
  // The next question, revealed, has its full answer open already
  rerender(view(1))
  await user.click(screen.getByRole('button', { name: 'Reveal answer' }))
  expect(screen.getByRole('button', { name: 'Full answer' })).toHaveAttribute(
    'aria-expanded',
    'true',
  )
  // And so does the page after a reload, where nothing else is open
  unmount()
  render(view(0))
  await user.click(screen.getByRole('button', { name: 'Reveal answer' }))
  expect(screen.getByRole('button', { name: 'Full answer' })).toHaveAttribute(
    'aria-expanded',
    'true',
  )
  expect(screen.getByRole('button', { name: 'How to structure it' })).toHaveAttribute(
    'aria-expanded',
    'false',
  )
})

test('with no key points the full answer starts open, so a reveal is never empty', async () => {
  const user = userEvent.setup()
  const bare = { ...questionByNumber('ACC-5')!, keyPoints: undefined }
  render(
    <QuestionDetail
      list={[bare]}
      index={0}
      chapterOf={chapterOf}
      onGo={() => {}}
      onOpenLesson={() => {}}
    />,
  )
  await user.click(screen.getByRole('button', { name: 'Reveal answer' }))
  expect(screen.queryByRole('region', { name: 'Key points to remember' })).not.toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Full answer' })).toHaveAttribute(
    'aria-expanded',
    'true',
  )
  expect(screen.getByRole('region', { name: 'Ideal answer' })).toBeVisible()
})

test('other wordings sit under the question, closed for each question, before and after revealing', async () => {
  const user = userEvent.setup()
  const [a, b] = [questionByNumber('ACC-1')!, questionByNumber('ACC-5')!]
  expect(a.variants?.length).toBeGreaterThan(0)
  const view = (index: number) => (
    <QuestionDetail
      list={[a, { ...b, variants: undefined }]}
      index={index}
      chapterOf={chapterOf}
      onGo={() => {}}
      onOpenLesson={() => {}}
    />
  )
  const { rerender } = render(view(0))
  // Right under the title, in the body, whether or not the answer shows
  const toggle = screen.getByRole('button', { name: 'Other wordings' })
  const title = screen.getByRole('heading', { level: 1 })
  expect(title.parentElement).toContainElement(toggle)
  expect(
    toggle.compareDocumentPosition(screen.getByRole('button', { name: 'Reveal answer' })),
  ).toBe(Node.DOCUMENT_POSITION_FOLLOWING)
  expect(toggle).toHaveAttribute('aria-expanded', 'false')
  expect(screen.queryByRole('region', { name: 'Also asked as' })).not.toBeInTheDocument()
  await user.click(toggle)
  expect(toggle).toHaveAttribute('aria-expanded', 'true')
  const list = within(screen.getByRole('region', { name: 'Also asked as' }))
  expect(list.getAllByRole('listitem')).toHaveLength(a.variants!.length)
  // It is not one of the answer's parts, and revealing leaves it open
  await user.click(screen.getByRole('button', { name: 'Reveal answer' }))
  expect(screen.getByRole('button', { name: 'Other wordings' })).toBe(toggle)
  expect(toggle).toHaveAttribute('aria-expanded', 'true')
  // The next question starts it closed, and with no wordings has no toggle
  rerender(view(1))
  expect(screen.queryByRole('button', { name: 'Other wordings' })).not.toBeInTheDocument()
  rerender(view(0))
  expect(screen.getByRole('button', { name: 'Other wordings' })).toHaveAttribute(
    'aria-expanded',
    'false',
  )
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
  // The band is spelled out here and nowhere else on the card, with no "last time" after it
  expect(top).not.toHaveTextContent(/last time/)
  await user.click(screen.getByRole('button', { name: 'Reveal answer' }))
  await user.click(screen.getByRole('button', { name: 'Your past attempts (2)' }))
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

test('the top row is icons: how hard, the last drill and its hint, the note, the shortcuts', async () => {
  const user = userEvent.setup()
  const { recordDrill, resetProgress, setNote } = await import('@/data/progress')
  resetProgress()
  const q = questionByNumber('ACC-5')!
  recordDrill(q.id, { verdict: 'almost', points: ['hit', 'hit', 'missed'], hinted: true })
  setNote(q.id, 'Remember the shield')
  renderWith()
  const row = within(screen.getByRole('article').firstElementChild as HTMLElement)
  // The difficulty is its bars, named for screen readers (and its tooltip), not spelled out
  const level = DIFFICULTIES.find((d) => d.id === q.difficulty)!.label
  expect(row.getByText(level, { selector: '.sr-only' })).toBeInTheDocument()
  // A hint is a bulb beside the band, which is spelled out here only
  expect(row.getByText('Almost There')).toBeInTheDocument()
  expect(row.getByText('With a hint', { selector: '.sr-only' })).toBeInTheDocument()
  // Note and Shortcuts are icons whose names are their labels
  expect(row.getByRole('button', { name: 'Edit note' })).toHaveTextContent('')
  const keys = row.getByRole('button', { name: 'Shortcuts' })
  expect(keys).toHaveTextContent('')
  await user.click(keys)
  const popover = within(screen.getByRole('dialog', { name: 'Keyboard shortcuts' }))
  // Keys beside icons, no sentences: each row still has one name for a screen reader
  expect(popover.getByText('Left and right arrows: previous and next question')).toBeInTheDocument()
  expect(popover.getByText('Space: reveal or hide the answer')).toBeInTheDocument()
  expect(popover.getByText('Escape: close the Coach')).toBeInTheDocument()
  expect(popover.getAllByRole('listitem')).toHaveLength(3)
  resetProgress()
})

test('a set or My questions has no Filters button, since there is nothing to filter', () => {
  const list = [questionByNumber('ACC-5')!, questionByNumber('ACC-6')!]
  render(
    <QuestionDetail
      list={list}
      index={0}
      bank={{
        browsing: { scope: 'Set: Mixed', filters: [] },
        topic: 'Mixed',
        listFor: () => list,
        onSwitch: () => {},
        onBack: () => {},
        onTopic: () => {},
      }}
      chapterOf={chapterOf}
      onGo={() => {}}
      onOpenLesson={() => {}}
    />,
  )
  expect(screen.queryByRole('button', { name: /^Filters/ })).not.toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Contents' })).toHaveTextContent('')
})
