import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { conversationById, recordSessionConcept, resetProgress } from '@/data/progress'
import { syllabusFor } from '@/data/syllabus'
import { drillQuestions } from '@/data/drillOrder'
import { currentRole } from '@/lib/role'
import { SessionView } from './SessionView'

// A fake tutor standing in for server/session.ts: opens on the first concept, then marks it
// understood after the student's answer and moves to the second.
const syllabus = syllabusFor('acc-fs-3')
const calls: { text: string; focus: { id: string } | null }[] = []
beforeEach(() => {
  resetProgress()
  calls.length = 0
  vi.stubGlobal('fetch', async (_url: string, init: { body: string }) => {
    const body = JSON.parse(init.body)
    calls.push(body)
    const opening = !body.text
    return {
      ok: true,
      json: async () =>
        opening
          ? {
              reply: 'Welcome. Why is depreciation called non-cash?',
              current: syllabus[0].id,
              updates: [],
            }
          : {
              reply: 'Exactly. Next, the tax shield: what does it save?',
              current: syllabus[1].id,
              updates: [{ concept: syllabus[0].id, status: 'understood' }],
            },
    }
  })
})
afterEach(() => vi.unstubAllGlobals())

test('a study session works through its concepts, saving each check', async () => {
  const user = userEvent.setup()
  render(<SessionView session={{ kind: 'lesson', lessonId: 'acc-fs-3' }} onOpenLesson={() => {}} />)
  // The concepts are tracked, not shown
  expect(screen.queryByRole('region', { name: 'Concepts in this session' })).not.toBeInTheDocument()
  // The tutor opens instead of the scripted opener
  expect(
    await screen.findByText('Welcome. Why is depreciation called non-cash?'),
  ).toBeInTheDocument()
  await user.type(screen.getByRole('textbox', { name: 'Your response' }), 'No cash leaves.{Enter}')
  expect(await screen.findByText(/Next, the tax shield/)).toBeInTheDocument()
  // Saved, so the Study Sessions card and Focus Areas can see it
  const saved = JSON.parse(localStorage.getItem('question-progress') ?? '{}')
  expect(saved.sessions['acc-fs-3'][syllabus[0].id].status).toBe('understood')
})

test('the field hints that the coach gives the full answer on request, and follows an attached question', async () => {
  const user = userEvent.setup()
  render(<SessionView session={{ kind: 'lesson', lessonId: 'acc-fs-3' }} onOpenLesson={() => {}} />)
  await screen.findByText('Welcome. Why is depreciation called non-cash?')
  const field = screen.getByRole('textbox', { name: 'Your response' })
  expect(field).toHaveAttribute('placeholder', 'Answer, or ask for the full answer')
  const picker = await openPicker(user)
  await user.click(picker.getAllByRole('button', { name: /^[A-Z]+-\d+\b/ })[0])
  await screen.findByRole('group', { name: /^Attached/ })
  expect(field).toHaveAttribute('placeholder', 'Ask about this question')
})

test('In this session: each concept’s state, the current goal, the conversations and New conversation', async () => {
  const user = userEvent.setup()
  recordSessionConcept('acc-fs-3', syllabus[2].id, 'shaky')
  const opened: string[] = []
  render(
    <SessionView
      session={{ kind: 'lesson', lessonId: 'acc-fs-3' }}
      onOpenLesson={() => {}}
      onOpenConversation={(id) => opened.push(id)}
    />,
  )
  await screen.findByText('Welcome. Why is depreciation called non-cash?')
  const rail = within(screen.getByRole('complementary', { name: 'In this session' }))
  expect(rail.getByText(`0 of ${syllabus.length} understood · 1 shaky`)).toBeInTheDocument()
  expect(rail.getByRole('img', { name: 'Shaky' })).toBeInTheDocument()
  expect(rail.getByText('Shaky, we’ll come back to it')).toBeInTheDocument()
  // Nothing said yet: no conversation to list, nor a new one to start
  expect(rail.queryByRole('button', { name: 'New conversation' })).not.toBeInTheDocument()

  await user.type(screen.getByRole('textbox', { name: 'Your response' }), 'No cash leaves.{Enter}')
  await screen.findByText(/Next, the tax shield/)
  expect(rail.getByText(`1 of ${syllabus.length} understood · 1 shaky`)).toBeInTheDocument()
  const items = rail.getAllByRole('listitem')
  expect(within(items[0]).getByRole('img', { name: 'Understood' })).toBeInTheDocument()
  expect(within(items[1]).getByRole('img', { name: 'Current' })).toBeInTheDocument()
  expect(items[1]).toHaveAttribute('aria-current', 'step')
  expect(items[1]).toHaveTextContent(syllabus[1].goal)
  expect(rail.getByText(/^Started \w+ \d+ · 1 conversation$/)).toBeInTheDocument()
  // Narrower screens reach the same content from the breadcrumb bar
  expect(screen.getByRole('button', { name: `Concept 2 of ${syllabus.length}` })).toHaveAttribute(
    'aria-haspopup',
    'dialog',
  )
  await user.click(rail.getByRole('button', { name: 'New conversation' }))
  expect(opened).toEqual(['new'])
})

test('a new session starts on its first concept, with only the typing mark until the tutor opens', async () => {
  // The tutor's opening suggests a later concept (a weak spot); the student hasn't chosen yet
  let open!: () => void
  vi.stubGlobal('fetch', async () => {
    await new Promise<void>((resolve) => (open = resolve))
    return {
      ok: true,
      json: async () => ({
        reply: 'Shall we start with the tax shield?',
        current: syllabus[2].id,
        updates: [],
      }),
    }
  })
  render(
    <SessionView
      session={{ kind: 'lesson', lessonId: 'acc-fs-3' }}
      onOpenLesson={() => {}}
      onOpenConversation={() => {}}
    />,
  )
  const rail = within(screen.getByRole('complementary', { name: 'In this session' }))
  const first = () => rail.getAllByRole('listitem')[0]
  expect(first()).toHaveAttribute('aria-current', 'step')
  // No scripted opener above the typing mark
  expect(screen.getByLabelText('Coach is typing')).toBeInTheDocument()
  expect(document.querySelector('[data-speaker="coach"]')).toBeNull()
  await vi.waitFor(() => open())
  await screen.findByText('Shall we start with the tax shield?')
  expect(screen.queryByLabelText('Coach is typing')).not.toBeInTheDocument()
  expect(first()).toHaveAttribute('aria-current', 'step')
})

test('opened from Focus Areas, the tutor is told which concept to start with', async () => {
  render(
    <SessionView
      session={{ kind: 'lesson', lessonId: 'acc-fs-3' }}
      focus="depreciation-tax-shield"
      onOpenLesson={() => {}}
    />,
  )
  await screen.findByText('Welcome. Why is depreciation called non-cash?')
  expect(calls[0].focus?.id).toBe('depreciation-tax-shield')
})

test('multiline messages retain exact text and harmless markup when saved and reopened', async () => {
  const user = userEvent.setup()
  const url = `https://example.com/${'financial-reference-'.repeat(30)}`
  const tutorText = `First line.\n\nSecond line: ${url}\n<script>alert("tutor")</script>`
  const studentText = `My answer.\n\nTwo  spaces stay.\n${url}\n<script>alert("student")</script>`
  vi.stubGlobal('fetch', async (_url: string, init: { body: string }) => {
    const body = JSON.parse(init.body)
    calls.push(body)
    return {
      ok: true,
      json: async () => ({
        reply: body.text ? 'Saved your answer.' : tutorText,
        current: syllabus[0].id,
        updates: [],
      }),
    }
  })
  const view = (conversation?: string) => (
    <SessionView
      session={{ kind: 'lesson', lessonId: 'acc-fs-3' }}
      conversation={conversation}
      onOpenLesson={() => {}}
    />
  )
  const first = render(view())
  expect((await screen.findByText(tutorText, { normalizer: (text) => text })).textContent).toBe(
    tutorText,
  )
  await user.click(screen.getByRole('textbox', { name: 'Your response' }))
  await user.paste(studentText)
  await user.click(screen.getByRole('button', { name: 'Send' }))
  await screen.findByText('Saved your answer.')
  expect(calls[1].text).toBe(studentText)
  const id = new URL(window.location.href).searchParams.get('c')!
  const saved = JSON.parse(localStorage.getItem('question-progress') ?? '{}')
  expect(saved.conversations[id].messages).toEqual([
    { from: 'coach', text: tutorText },
    { from: 'student', text: studentText },
    { from: 'coach', text: 'Saved your answer.' },
  ])
  expect(first.container.querySelector('script')).toBeNull()
  first.unmount()

  const reopened = render(view(id))
  for (const text of [tutorText, studentText]) {
    expect(screen.getByText(text, { normalizer: (value) => value }).textContent).toBe(text)
  }
  expect(reopened.container.querySelector('script')).toBeNull()
  expect(calls).toHaveLength(2)
})

test('each time you study is a saved conversation: reopening resumes it, and you can start a new one', async () => {
  const user = userEvent.setup()
  const opened: string[] = []
  const view = (conversation?: string) => (
    <SessionView
      session={{ kind: 'lesson', lessonId: 'acc-fs-3' }}
      conversation={conversation}
      onOpenConversation={(id) => opened.push(id)}
      onOpenLesson={() => {}}
    />
  )
  const first = render(view())
  await screen.findByText('Welcome. Why is depreciation called non-cash?')
  await user.type(screen.getByRole('textbox', { name: 'Your response' }), 'No cash leaves.{Enter}')
  await screen.findByText(/Next, the tax shield/)
  // The conversation's id goes in the URL, so a reload reopens it
  const id = new URL(window.location.href).searchParams.get('c')
  expect(id).toBeTruthy()
  first.unmount()

  // Coming back resumes it, without a new opening, and without counting as activity
  const calledBefore = calls.length
  const savedAt = conversationById(id!)!.updatedAt
  await new Promise((r) => setTimeout(r, 5))
  const second = render(view())
  expect(screen.getByText('No cash leaves.')).toBeInTheDocument()
  expect(screen.getByText(/Next, the tax shield/)).toBeInTheDocument()
  expect(calls.length).toBe(calledBefore)
  expect(conversationById(id!)!.updatedAt).toBe(savedAt)

  // New conversation begins a new one (there's no list of past conversations here)
  expect(screen.queryByRole('button', { name: /^Conversations/ })).not.toBeInTheDocument()
  await user.click(screen.getByRole('button', { name: 'New conversation' }))
  expect(opened).toEqual(['new'])
  second.unmount()

  // A new one starts fresh with the tutor's opening
  render(view('new'))
  expect(
    await screen.findByText('Welcome. Why is depreciation called non-cash?'),
  ).toBeInTheDocument()
  expect(screen.queryByText('No cash leaves.')).not.toBeInTheDocument()
})

// Opens the + menu's picker.
async function openPicker(user: ReturnType<typeof userEvent.setup>) {
  await user.click(screen.getByRole('button', { name: 'Coach actions' }))
  await user.click(screen.getByRole('menuitem', { name: 'Attach question' }))
  return within(await screen.findByRole('dialog', { name: 'Attach a question' }))
}
type Sent = { text: string; attached: unknown }

test('the + menu attaches a question from the bank: a removable chip, its answer hidden until shown, sent with the next turn', async () => {
  const user = userEvent.setup()
  const { CHAPTERS } = await import('@/data/curriculum')
  const { TOPIC_QUESTIONS } = await import('@/data/questions')
  const all = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
  const ours = all.find((x) => x.lesson === 'acc-fs-3')!
  const other = all.find((x) => x.lesson !== 'acc-fs-3')!
  render(
    <SessionView
      session={{ kind: 'lesson', lessonId: 'acc-fs-3' }}
      onOpenConversation={() => {}}
      onOpenLesson={() => {}}
    />,
  )
  await screen.findByText('Welcome. Why is depreciation called non-cash?')
  // The menu only attaches: choosing a session and starting a new conversation live elsewhere
  await user.click(screen.getByRole('button', { name: 'Coach actions' }))
  expect(screen.getAllByRole('menuitem').map((item) => item.textContent)).toEqual([
    'Add filesUpload from computer',
    'Attach questionChoose from Questions',
  ])
  await user.click(screen.getByRole('button', { name: 'Coach actions' }))

  // The picker opens on this session's questions, focus in its search, answers not shown
  let picker = await openPicker(user)
  expect(picker.getByRole('searchbox', { name: 'Search questions' })).toHaveFocus()
  expect(picker.getByRole('button', { name: new RegExp(`^${ours.number}\\b`) })).toBeVisible()
  expect(picker.queryByText(ours.a)).not.toBeInTheDocument()
  // Search covers the whole bank
  await user.type(picker.getByRole('searchbox'), other.number)
  await user.click(picker.getByRole('button', { name: new RegExp(`^${other.number}\\b`) }))
  const chip = await screen.findByRole('group', { name: `Attached ${other.number}` })
  expect(chip).toHaveTextContent(other.q)
  expect(screen.getByRole('textbox', { name: 'Your response' })).toHaveFocus()
  // Removed, it's gone
  await user.click(within(chip).getByRole('button', { name: `Remove ${other.number}` }))
  expect(screen.queryByRole('group', { name: /^Attached/ })).not.toBeInTheDocument()

  // Attach this session's question, show its answer, then send
  picker = await openPicker(user)
  await user.click(picker.getByRole('button', { name: new RegExp(`^${ours.number}\\b`) }))
  const attached = await screen.findByRole('group', { name: `Attached ${ours.number}` })
  const toggle = within(attached).getByRole('button', { name: 'Show answer' })
  expect(toggle).toHaveAttribute('aria-expanded', 'false')
  const answer = document.getElementById(toggle.getAttribute('aria-controls')!)!
  expect(answer).toHaveTextContent(ours.a.slice(0, 40))
  expect(answer).not.toBeVisible()
  await user.click(toggle)
  expect(answer).toBeVisible()
  expect(toggle).toHaveAccessibleName('Hide answer')
  await user.type(
    screen.getByRole('textbox', { name: 'Your response' }),
    'Walk me through it.{Enter}',
  )
  await screen.findByText(/Next, the tax shield/)
  const sent = calls.at(-1) as unknown as Sent
  expect(sent.text).toBe('Walk me through it.')
  expect(sent.attached).toEqual({ number: ours.number, q: ours.q, a: ours.a, answerShown: true })
  // It goes with that turn only, and the transcript keeps which question it was
  expect(screen.queryByRole('group', { name: /^Attached/ })).not.toBeInTheDocument()
  expect(screen.getByText(`${ours.number} · ${ours.q}`, { exact: false })).toBeInTheDocument()
})

test('the tutor is told when an attached question’s answer was never shown', async () => {
  const user = userEvent.setup()
  render(<SessionView session={{ kind: 'lesson', lessonId: 'acc-fs-3' }} onOpenLesson={() => {}} />)
  await screen.findByText('Welcome. Why is depreciation called non-cash?')
  const picker = await openPicker(user)
  await user.click(picker.getAllByRole('button', { name: /^[A-Z]+-\d+\b/ })[0])
  await screen.findByRole('group', { name: /^Attached/ })
  await user.type(screen.getByRole('textbox', { name: 'Your response' }), 'Help?{Enter}')
  await screen.findByText(/Next, the tax shield/)
  expect((calls.at(-1) as unknown as Sent).attached).toMatchObject({ answerShown: false })
  // Without anything attached, nothing goes
  const before = calls.length
  await user.type(screen.getByRole('textbox', { name: 'Your response' }), 'More?{Enter}')
  await vi.waitFor(() => expect(calls).toHaveLength(before + 1))
  expect((calls.at(-1) as unknown as Sent).attached).toBeNull()
})

test('Add files: text files go with the next turn only, and the transcript keeps just their names', async () => {
  const user = userEvent.setup({ applyAccept: false })
  render(<SessionView session={{ kind: 'lesson', lessonId: 'acc-fs-3' }} onOpenLesson={() => {}} />)
  await screen.findByText('Welcome. Why is depreciation called non-cash?')
  const field = screen.getByRole('textbox', { name: 'Your response' })
  const pick = async (...files: File[]) => {
    await user.click(screen.getByRole('button', { name: 'Coach actions' }))
    await user.click(screen.getByRole('menuitem', { name: 'Add files' }))
    await user.upload(document.querySelector<HTMLInputElement>('input[type=file]')!, files)
  }
  // The Coach's limits and messages
  await pick(new File(['%PDF'], 'deck.pdf', { type: 'application/pdf' }))
  expect(await screen.findByRole('status')).toHaveTextContent(
    'Supported files are .txt, .md, .csv, and .json up to 12 KB each.',
  )
  await pick(
    new File(['D&A is non-cash.'], 'notes.md', { type: 'text/markdown' }),
    new File(['year,da\n1,10'], 'model.csv', { type: 'text/csv' }),
  )
  expect(await screen.findByRole('list', { name: 'Attached files' })).toHaveTextContent(
    'notes.mdmodel.csv',
  )
  expect(screen.queryByRole('status')).not.toBeInTheDocument()
  expect(field).toHaveFocus()
  await user.type(field, 'Check my notes.{Enter}')
  await screen.findByText(/Next, the tax shield/)
  expect(calls.at(-1)).toMatchObject({
    text: 'Check my notes.',
    files: [
      { name: 'notes.md', content: 'D&A is non-cash.' },
      { name: 'model.csv', content: 'year,da\n1,10' },
    ],
  })
  expect(screen.queryByRole('list', { name: 'Attached files' })).not.toBeInTheDocument()
  const text = 'Attached: notes.md, model.csv\n\nCheck my notes.'
  expect(screen.getByText(text, { normalizer: (value) => value })).toBeInTheDocument()
  // Saved with the names only; the next turn carries no files
  const id = new URL(window.location.href).searchParams.get('c')!
  expect(JSON.stringify(conversationById(id))).not.toContain('D&A is non-cash.')
  const before = calls.length
  await user.type(field, 'More?{Enter}')
  await vi.waitFor(() => expect(calls).toHaveLength(before + 1))
  expect(calls.at(-1)).not.toHaveProperty('files')
})

test('a late tutor response after leaving cannot mark concepts or save a reply', async () => {
  const { act } = await import('@testing-library/react')
  let finish!: (value: unknown) => void
  let signal: AbortSignal | undefined
  vi.stubGlobal('fetch', (_: unknown, init: RequestInit) => {
    signal = init.signal ?? undefined
    return new Promise((resolve) => {
      finish = resolve
    })
  })
  const view = render(
    <SessionView session={{ kind: 'lesson', lessonId: 'acc-fs-3' }} onOpenLesson={() => {}} />,
  )
  await vi.waitFor(() => expect(finish).toBeTypeOf('function'))
  view.unmount()
  expect(signal?.aborted).toBe(true)
  await act(async () => {
    finish({
      ok: true,
      json: async () => ({
        reply: 'Late.',
        current: syllabus[0].id,
        updates: [{ concept: syllabus[0].id, status: 'understood' }],
      }),
    })
  })
  const saved = JSON.parse(localStorage.getItem('question-progress') ?? '{}')
  expect(saved.sessions?.['acc-fs-3']).toBeUndefined()
})

test('same-task repeated submit sends one tutor turn and always releases the busy state', async () => {
  const { act, fireEvent } = await import('@testing-library/react')
  render(<SessionView session={{ kind: 'lesson', lessonId: 'acc-fs-3' }} onOpenLesson={() => {}} />)
  await screen.findByText('Welcome. Why is depreciation called non-cash?')
  const input = screen.getByRole('textbox', { name: 'Your response' })
  fireEvent.change(input, { target: { value: 'Synthetic answer' } })
  const form = input.closest('form')!
  act(() => {
    fireEvent.submit(form)
    fireEvent.submit(form)
  })
  await screen.findByText(/Next, the tax shield/)
  expect(calls.filter((call) => call.text === 'Synthetic answer')).toHaveLength(1)
  expect(screen.queryByLabelText('Coach is typing')).not.toBeInTheDocument()
})

test('reset while a tutor turn is pending wins over its late concept updates', async () => {
  const { act } = await import('@testing-library/react')
  render(<SessionView session={{ kind: 'lesson', lessonId: 'acc-fs-3' }} onOpenLesson={() => {}} />)
  await screen.findByText('Welcome. Why is depreciation called non-cash?')
  let finish!: (value: unknown) => void
  vi.stubGlobal(
    'fetch',
    () =>
      new Promise((resolve) => {
        finish = resolve
      }),
  )
  await userEvent
    .setup()
    .type(screen.getByRole('textbox', { name: 'Your response' }), 'Before reset{Enter}')
  await vi.waitFor(() => expect(finish).toBeTypeOf('function'))
  act(() => resetProgress())
  await act(async () => {
    finish({
      ok: true,
      json: async () => ({
        reply: 'Late reset reply.',
        current: syllabus[1].id,
        updates: [{ concept: syllabus[0].id, status: 'understood' }],
      }),
    })
  })
  const saved = JSON.parse(localStorage.getItem('question-progress') ?? '{}')
  expect(saved.sessions?.['acc-fs-3']).toBeUndefined()
  expect(Object.keys(saved.conversations ?? {})).toHaveLength(0)
  expect(screen.queryByText('Late reset reply.')).not.toBeInTheDocument()
})

test('a fresh turn after reset starts a new saved conversation without restoring old messages or concepts', async () => {
  const { act } = await import('@testing-library/react')
  render(<SessionView session={{ kind: 'lesson', lessonId: 'acc-fs-3' }} onOpenLesson={() => {}} />)
  await screen.findByText('Welcome. Why is depreciation called non-cash?')
  const user = userEvent.setup()
  const input = screen.getByRole('textbox', { name: 'Your response' })
  await user.type(input, 'First answer{Enter}')
  await screen.findByText(/Next, the tax shield/)
  const oldId = new URL(location.href).searchParams.get('c')!
  act(() => resetProgress())
  let request: Record<string, unknown> | undefined
  vi.stubGlobal('fetch', async (_url: string, init: { body: string }) => {
    request = JSON.parse(init.body)
    return {
      ok: true,
      json: async () => ({
        reply: 'Fresh reply.',
        current: syllabus[2].id,
        updates: [{ concept: syllabus[2].id, status: 'shaky' }],
      }),
    }
  })
  await user.type(input, 'A later turn{Enter}')
  await screen.findByText('Fresh reply.')
  const saved = JSON.parse(localStorage.getItem('question-progress') ?? '{}')
  const freshId = new URL(location.href).searchParams.get('c')!
  expect(freshId).not.toBe(oldId)
  expect(saved.conversations[oldId]).toBeUndefined()
  expect(saved.conversations[freshId].messages).toEqual([
    { from: 'student', text: 'A later turn' },
    { from: 'coach', text: 'Fresh reply.' },
  ])
  expect(saved.conversations[freshId].covered).toEqual([syllabus[2].id])
  expect(saved.sessions['acc-fs-3'][syllabus[0].id]).toBeUndefined()
  expect(saved.sessions['acc-fs-3'][syllabus[2].id].status).toBe('shaky')
  expect(request).toMatchObject({
    history: [],
    status: {},
    current: null,
    record: [],
    fromDrill: null,
  })
  expect(screen.getByText('First answer')).toBeInTheDocument()
})

test("a study session offers a drill on its topic's questions, returning to the session", async () => {
  const user = userEvent.setup()
  const [first] = drillQuestions(currentRole(), 'Accounting', 'acc-fs-3')
  const n = drillQuestions(currentRole(), 'Accounting', 'acc-fs-3').length
  expect(n).toBeGreaterThan(1)
  render(<SessionView session={{ kind: 'lesson', lessonId: 'acc-fs-3' }} onOpenLesson={() => {}} />)
  await user.click(await screen.findByRole('button', { name: `Drill ${n} Questions` }))
  expect(window.location.pathname).toBe(`/questions/${first.number}`)
  const params = new URLSearchParams(window.location.search)
  expect(params.get('set')).toBe('lesson:accounting:acc-fs-3')
  expect(params.get('from')).toBe('/sessions/acc-fs-3')
})
