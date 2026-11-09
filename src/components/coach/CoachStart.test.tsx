import { act, render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import App from '@/App'
import { DEFAULT_SETUP, startMock } from '@/data/mock'
import { recordSessionConcept, resetProgress, saveMock } from '@/data/progress'
import { findLesson } from '@/data/sessions'
import { syllabusFor } from '@/data/syllabus'
import { takeCoachRequest } from '@/lib/coachBridge'
import { coachTab, sessionType } from '@/lib/coachMode'
import { LiveVoice } from '@/lib/liveVoice'

// jsdom has no speech; a test can turn it on (the read-aloud is a spy).
const speechOn = vi.hoisted(() => ({ value: false }))
vi.mock('@/lib/speech', async (original) => ({
  ...(await original<typeof import('@/lib/speech')>()),
  get speechSupported() {
    return speechOn.value
  },
  get voiceSupported() {
    return speechOn.value
  },
  useVoice: () => ({ speaking: false, say: vi.fn(), hush: vi.fn() }),
}))

beforeEach(() => {
  resetProgress()
  takeCoachRequest()
  coachTab.set('chat')
  sessionType.set('study')
  window.history.replaceState(null, '', '/coach')
})

const field = () => screen.getByRole('textbox', { name: /message$/ })
const tab = (name: string) => screen.getByRole('tab', { name })
const actions = (name: string) => within(screen.getByRole('region', { name }))

test('Chat is the general Coach: its starters, the attach action and send go to the Coach', async () => {
  const user = userEvent.setup()
  render(<App />)
  expect(tab('Chat')).toHaveAttribute('aria-selected', 'true')
  expect(screen.getByRole('heading', { level: 2, name: 'What can I help you with?' })).toBeVisible()
  expect(field()).toHaveAttribute('placeholder', 'Ask Coach')
  // No picker; Chat's voice button (GPT-Live); send waits for text
  expect(screen.queryByRole('button', { name: /^Session type/ })).not.toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Start voice conversation' })).toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Send' })).toBeDisabled()

  await user.click(actions('Suggestions').getByRole('button', { name: 'Build a prep plan' }))
  expect(window.location.pathname).toBe('/ask')
  expect(takeCoachRequest()).toEqual({
    kind: 'ask',
    text: 'Build my Investment Banking interview prep plan.',
  })
  // Ask's chat: AI Coach / Chat, and back to the start screen on Chat
  expect(screen.getByRole('navigation', { name: 'Breadcrumb' })).toHaveTextContent('AI Coach/Chat')
  await user.click(screen.getByRole('button', { name: 'Back to Chat' }))

  await user.type(field(), 'Why does EBITDA ignore capex?{Enter}')
  expect(takeCoachRequest()).toEqual({ kind: 'ask', text: 'Why does EBITDA ignore capex?' })
  await user.click(screen.getByRole('button', { name: 'Back to Chat' }))
  await user.click(screen.getByRole('button', { name: 'Coach actions' }))
  expect(screen.getAllByRole('menuitem').map((item) => item.textContent)).toEqual([
    'Add filesUpload from computer',
    'Attach your resumeFrom Resume Builder',
    'Attach questionChoose from Questions',
  ])
  await user.keyboard('{Escape}')
  // The Coach's chats are in the sidebar's history, not behind a link here
  expect(screen.queryByRole('button', { name: 'Your chats' })).not.toBeInTheDocument()
})

test('Attach question picks from the whole bank, by search, topic and difficulty, attaches it, and opens a Coach chat about it', async () => {
  const user = userEvent.setup()
  const { TOPIC_QUESTIONS } = await import('@/data/questions')
  render(<App />)
  const plus = screen.getByRole('button', { name: 'Coach actions' })
  const open = async () => {
    await user.click(plus)
    await user.click(screen.getByRole('menuitem', { name: 'Attach question' }))
    return screen.findByRole('dialog', { name: 'Attach question' })
  }
  // A panel over the composer, the start screen left in view; Escape and a click outside close it
  expect(await open()).toHaveAttribute('aria-modal', 'false')
  expect(screen.getByRole('heading', { name: 'What can I help you with?' })).toBeVisible()
  await user.keyboard('{Escape}')
  expect(screen.queryByRole('dialog')).not.toBeInTheDocument()
  expect(plus).toHaveFocus()
  await open()
  await user.click(screen.getByRole('heading', { name: 'What can I help you with?' }))
  expect(screen.queryByRole('dialog')).not.toBeInTheDocument()
  expect(plus).toHaveFocus()

  const picker = within(await open())
  expect(picker.getByRole('searchbox', { name: 'Search questions' })).toHaveFocus()
  expect(picker.getByRole('status')).toHaveTextContent('1852 questions, the first 50 shown')
  expect(picker.getAllByRole('button', { name: /^[A-Z]+-\d+/ })).toHaveLength(50)

  // Topic and difficulty narrow it; every row says its number, topic and difficulty, never its answer
  await user.selectOptions(picker.getByRole('combobox', { name: 'Topic' }), 'Valuation')
  await user.selectOptions(picker.getByRole('combobox', { name: 'Difficulty' }), 'hard')
  const hard = TOPIC_QUESTIONS.Valuation.filter((x) => x.difficulty === 'hard')
  expect(picker.getByRole('status')).toHaveTextContent(`${hard.length} matches`)
  const rows = picker.getAllByRole('button', { name: /^VAL-\d+ Valuation Hard / })
  expect(rows).toHaveLength(Math.min(hard.length, 50))
  expect(picker.queryByText(hard[0].a)).not.toBeInTheDocument()
  await user.type(picker.getByRole('searchbox'), hard[0].number)
  await user.click(picker.getByRole('button', { name: new RegExp(`^${hard[0].number}\\b`) }))

  // Attached on the composer, as the Coach shows one: the answer opens under it, Full answer or
  // Key points; showing it tells the Coach
  const card = within(await screen.findByRole('group', { name: `Attached ${hard[0].number}` }))
  expect(field()).toHaveFocus()
  expect(card.getByText(hard[0].q)).toBeVisible()
  expect(card.queryByText(hard[0].a)).not.toBeVisible()
  await user.click(card.getByRole('button', { name: 'Show answer' }))
  expect(card.getByText(hard[0].a)).toBeVisible()
  if (hard[0].keyPoints?.length) {
    await user.click(card.getByRole('tab', { name: 'Key points' }))
    expect(card.getByText(hard[0].keyPoints[0])).toBeVisible()
  }
  // Sent alone, it opens the Coach's chat about it
  await user.click(screen.getByRole('button', { name: 'Send' }))
  await waitFor(() => expect(window.location.pathname).toBe('/ask'))
  expect(takeCoachRequest()).toEqual({ kind: 'question', id: hard[0].id, answerShown: true })
})

test('Chat sends added files with its message, within the Coach limits', async () => {
  const user = userEvent.setup({ applyAccept: false })
  render(<App />)
  const pick = async (...files: File[]) => {
    await user.click(screen.getByRole('button', { name: 'Coach actions' }))
    await user.click(screen.getByRole('menuitem', { name: 'Add files' }))
    await user.upload(document.querySelector<HTMLInputElement>('input[type=file]')!, files)
  }
  await pick(new File(['%PDF'], 'deck.pdf', { type: 'application/pdf' }))
  expect(await screen.findByRole('status')).toHaveTextContent(
    'Supported files are .txt, .md, .csv, and .json up to 12 KB each.',
  )
  await pick(new File(['Revenue grew 12%.'], 'notes.txt', { type: 'text/plain' }))
  const list = await screen.findByRole('list', { name: 'Attached files' })
  expect(list).toHaveTextContent('notes.txt')
  expect(field()).toHaveFocus()
  await user.type(field(), 'Summarize my notes{Enter}')
  expect(takeCoachRequest()).toEqual({
    kind: 'ask',
    text: 'Summarize my notes',
    files: [{ name: 'notes.txt', type: 'text/plain', size: 17, content: 'Revenue grew 12%.' }],
  })
})

test('Chat stops a message the Coach would not take, and says so, instead of opening an empty chat', async () => {
  const user = userEvent.setup()
  render(<App />)
  // Pasted: typing thousands of characters one at a time would be slow
  await user.click(field())
  await user.paste('x'.repeat(8001))
  await user.keyboard('{Enter}')
  expect(await screen.findByRole('status')).toHaveTextContent(
    'Your message is too long for one Coach request. Shorten it.',
  )
  expect(takeCoachRequest()).toBeNull()
  expect(window.location.pathname).toBe('/coach')
  // One character less, and it goes
  await user.keyboard('{Backspace}{Enter}')
  expect(takeCoachRequest()).toEqual({ kind: 'ask', text: 'x'.repeat(8000) })
})

test('Chat stops added files whose message makes the request too large for the Coach, and sends them once it fits', async () => {
  const user = userEvent.setup({ applyAccept: false })
  render(<App />)
  await user.click(screen.getByRole('button', { name: 'Coach actions' }))
  await user.click(screen.getByRole('menuitem', { name: 'Add files' }))
  await user.upload(
    document.querySelector<HTMLInputElement>('input[type=file]')!,
    new File(['y'.repeat(7000)], 'notes.txt', { type: 'text/plain' }),
  )
  await screen.findByRole('list', { name: 'Attached files' })
  await user.click(field())
  await user.paste('z'.repeat(1000))
  await user.keyboard('{Enter}')
  expect(await screen.findByRole('status')).toHaveTextContent(
    'Attached text is too large for one Coach request. Remove a file or shorten your message.',
  )
  expect(takeCoachRequest()).toBeNull()
  // Shortened enough, the same files go
  await user.keyboard('{Backspace>400/}{Enter}')
  expect(takeCoachRequest()).toMatchObject({
    kind: 'ask',
    text: 'z'.repeat(600),
    files: [{ name: 'notes.txt', size: 7000 }],
  })
})

test('the Chat | Study switch: arrows move and select, and the choice is remembered', async () => {
  const user = userEvent.setup()
  const { unmount } = render(<App />)
  tab('Chat').focus()
  await user.keyboard('{ArrowRight}')
  expect(tab('Study')).toHaveFocus()
  expect(tab('Study')).toHaveAttribute('aria-selected', 'true')
  expect(tab('Study')).toHaveAttribute('aria-controls', screen.getByRole('tabpanel').id)
  expect(
    screen.getByRole('heading', { level: 2, name: 'What do you want to learn?' }),
  ).toBeVisible()
  await user.keyboard('{Home}')
  expect(tab('Chat')).toHaveAttribute('aria-selected', 'true')
  await user.keyboard('{End}')
  unmount()
  render(<App />)
  expect(tab('Study')).toHaveAttribute('aria-selected', 'true')
  expect(localStorage.getItem('coach-tab')).toBe('sessions')
})

test('the session type picker: a radio menu of Study and Mock interview by keyboard, remembered, Escape returns', async () => {
  const user = userEvent.setup()
  coachTab.set('sessions')
  render(<App />)
  const pill = screen.getByRole('button', { name: 'Session type: Study' })
  pill.focus()
  await user.keyboard('{ArrowDown}')
  const menu = within(screen.getByRole('menu', { name: 'Mode' }))
  expect(menu.getAllByRole('menuitemradio').map((item) => item.textContent)).toEqual([
    'Study',
    'Mock interview',
  ])
  expect(menu.getByRole('menuitemradio', { name: /^Study/ })).toHaveFocus()
  expect(menu.getByRole('menuitemradio', { name: /^Study/ })).toHaveAttribute(
    'aria-checked',
    'true',
  )
  await user.keyboard('{Escape}')
  expect(screen.queryByRole('menu')).not.toBeInTheDocument()
  expect(pill).toHaveFocus()
  await user.keyboard('{Enter}')
  await user.keyboard('{End}{Enter}')
  expect(screen.getByRole('button', { name: 'Session type: Mock interview' })).toHaveFocus()
  expect(sessionType.get()).toBe('mock')
  expect(
    screen.getByRole('heading', { level: 2, name: 'Practice for the real conversation.' }),
  ).toBeVisible()
  expect(field()).toHaveAttribute('placeholder', 'Describe the mock you want')
  // Mock's suggestions sit above the bar, under their heading (named for screen readers); each
  // row's second line is just how long it runs, with no level
  expect(await screen.findByRole('heading', { name: 'A good place to start' })).toBeInTheDocument()
  expect(screen.getAllByText(/^\d+ min$/)).toHaveLength(3)
  expect(screen.queryByText(/Standard|Advanced|Adaptive/)).not.toBeInTheDocument()
})

test('Study: typing lists matching sessions; Enter opens the best one or says none matched', async () => {
  const user = userEvent.setup()
  coachTab.set('sessions')
  render(<App />)
  await user.type(field(), 'terminal value')
  expect((await screen.findAllByRole('button', { name: /^Terminal Value/ }))[0]).toBeVisible()
  await user.keyboard('{Enter}')
  expect(window.location.pathname).toMatch(/^\/sessions\/./)
  // Inside: AI Coach / Study / the session, and the fixed mode in the composer
  expect(screen.getByRole('navigation', { name: 'Breadcrumb' })).toHaveTextContent(
    /^AI Coach\/Study\/Terminal Value/,
  )
  expect(screen.getByTitle('The mode is set for this conversation')).toHaveTextContent('Study')
  await user.click(screen.getByRole('button', { name: 'Back to Study' }))
  expect(window.location.pathname).toBe('/coach')
  expect(tab('Study')).toHaveAttribute('aria-selected', 'true')

  // With no session to match there's no list and no sentence, and sending asks the Coach instead
  await user.type(field(), 'qqqq')
  expect(screen.queryByRole('region', { name: 'Matching sessions' })).not.toBeInTheDocument()
  expect(screen.queryByText(/No study session matches/)).not.toBeInTheDocument()
  takeCoachRequest()
  await user.keyboard('{Enter}')
  expect(takeCoachRequest()).toEqual({ kind: 'ask', text: 'qqqq' })
})

test('Study takes files: Add files in its + (not Mock’s), and the session opens on the message and files', async () => {
  const sent: { text: string; files?: { name: string; content: string }[] }[] = []
  vi.stubGlobal('fetch', async (url: string, init: { body: string }) => {
    if (url === '/api/session') sent.push(JSON.parse(init.body))
    return { ok: false, json: async () => ({}) }
  })
  const user = userEvent.setup({ applyAccept: false })
  coachTab.set('sessions')
  sessionType.set('mock')
  render(<App />)
  const menu = async () => {
    await user.click(screen.getByRole('button', { name: 'Coach actions' }))
    const items = screen.getAllByRole('menuitem').map((item) => item.textContent)
    await user.keyboard('{Escape}')
    return items
  }
  expect(await menu()).toEqual(['Browse all interviews'])
  await user.click(screen.getByRole('button', { name: 'Session type: Mock interview' }))
  await user.click(screen.getByRole('menuitemradio', { name: /^Study/ }))
  expect(await menu()).toEqual([
    'Add filesUpload from computer',
    'Attach questionChoose from Questions',
  ])

  await user.click(screen.getByRole('button', { name: 'Coach actions' }))
  await user.click(screen.getByRole('menuitem', { name: 'Add files' }))
  await user.upload(document.querySelector<HTMLInputElement>('input[type=file]')!, [
    new File(['Gordon growth vs exit multiple.'], 'notes.md', { type: 'text/markdown' }),
  ])
  expect(await screen.findByRole('list', { name: 'Attached files' })).toHaveTextContent('notes.md')
  await user.type(field(), 'Terminal value{Enter}')
  expect(window.location.pathname).toMatch(/^\/sessions\/./)
  // The message, with the file's name, opens the conversation; the tutor gets the file itself
  const first = await screen.findByText(/^Attached: notes\.md/)
  expect(first.textContent).toBe('Attached: notes.md\n\nTerminal value')
  await vi.waitFor(() => expect(sent).toHaveLength(1))
  expect(sent[0]).toMatchObject({
    text: 'Terminal value',
    files: [{ name: 'notes.md', content: 'Gordon growth vs exit multiple.' }],
  })
  // Saved: the address holds the conversation, so a reload resumes instead of resending, and the
  // hand-off is gone from the history entry
  await waitFor(() => expect(new URL(window.location.href).searchParams.get('c')).not.toBe('new'))
  expect(window.history.state?.files).toBeUndefined()
  vi.unstubAllGlobals()
})

test('Study takes an attached question: the session that covers it opens on the message and the question', async () => {
  const sent: { text: string; attached?: { number: string } }[] = []
  vi.stubGlobal('fetch', async (url: string, init: { body: string }) => {
    if (url === '/api/session') sent.push(JSON.parse(init.body))
    return { ok: false, json: async () => ({}) }
  })
  const user = userEvent.setup()
  const { TOPIC_QUESTIONS } = await import('@/data/questions')
  const question = TOPIC_QUESTIONS.Valuation[0]
  coachTab.set('sessions')
  sessionType.set('study')
  render(<App />)
  await user.click(screen.getByRole('button', { name: 'Coach actions' }))
  await user.click(screen.getByRole('menuitem', { name: 'Attach question' }))
  const picker = within(await screen.findByRole('dialog', { name: 'Attach question' }))
  await user.type(picker.getByRole('searchbox'), question.number)
  await user.click(picker.getByRole('button', { name: new RegExp(`^${question.number}\\b`) }))
  expect(await screen.findByRole('group', { name: `Attached ${question.number}` })).toBeVisible()
  await user.type(field(), 'Explain this{Enter}')
  expect(window.location.pathname).toBe(`/sessions/${question.lesson}`)
  const first = await screen.findByText(new RegExp(`^${question.number} · `))
  expect(first.textContent).toBe(`${question.number} · ${question.q}\n\nExplain this`)
  await vi.waitFor(() => expect(sent).toHaveLength(1))
  expect(sent[0]).toMatchObject({ text: 'Explain this', attached: { number: question.number } })
  vi.unstubAllGlobals()
})

test('Mock interview starts setup with the message as the student’s first turn', async () => {
  const user = userEvent.setup()
  coachTab.set('sessions')
  sessionType.set('mock')
  render(<App />)
  await user.type(field(), 'A quick LBO round{Enter}')
  expect(window.location.pathname).toBe('/mock-interviews/new')
  const thread = within(await screen.findByRole('region', { name: 'Set up a mock interview' }))
  expect(await thread.findByText('A quick LBO round')).toBeInTheDocument()
  expect(screen.getByTitle('The mode is set for this conversation')).toHaveTextContent('Mode: Mock')
  await user.click(screen.getByRole('button', { name: 'Back to Study' }))
  expect(screen.getByRole('button', { name: 'Session type: Mock interview' })).toBeInTheDocument()
  // The first visit loads the question bank for setup, which is slow when the suite runs in parallel
}, 15000)

test('voice in Sessions is Mock’s: it starts setup in voice, with the typed message', async () => {
  speechOn.value = true
  const user = userEvent.setup()
  coachTab.set('sessions')
  render(<App />)
  // Study and Mock show the same controls, so nothing moves when the type changes
  expect(screen.getByRole('button', { name: 'Start dictation' })).toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Start voice conversation' })).toBeInTheDocument()
  await user.click(screen.getByRole('button', { name: 'Session type: Study' }))
  await user.click(screen.getByRole('menuitemradio', { name: /^Mock interview/ }))
  await user.type(field(), 'A quick LBO round')
  await user.click(screen.getByRole('button', { name: 'Start voice conversation' }))
  expect(window.location.pathname).toBe('/mock-interviews/new')
  expect(await screen.findByRole('button', { name: 'End voice' })).toBeInTheDocument()
  const thread = within(screen.getByRole('region', { name: 'Set up a mock interview' }))
  expect(thread.getByText('A quick LBO round')).toBeInTheDocument()
  // The request for voice is used up (toEqual skips undefined); the message stays on the entry
  expect(window.history.state).toEqual({ message: 'A quick LBO round' })
  speechOn.value = false
}, 15000)

test('Jump back in: three rows, study and mock in progress newest first, then a suggestion', async () => {
  // The study a second older than the mock: saved in the same millisecond, they'd tie.
  const now = Date.now()
  vi.spyOn(Date, 'now').mockReturnValue(now - 1000)
  recordSessionConcept('acc-fs-4', syllabusFor('acc-fs-4')[0].id, 'understood')
  vi.mocked(Date.now).mockRestore()
  saveMock(
    startMock({ ...DEFAULT_SETUP, mix: 'technical', length: 'quick' }, 'Investment Banking', {
      drills: {},
      starred: {},
    }),
  )
  coachTab.set('sessions')
  render(<App />)
  const list = within(await screen.findByRole('region', { name: 'Jump back in' }))
  const rows = list.getAllByRole('button', { name: /understood|Question/ })
  // Where each stands is said in words to screen readers, with when; no meter
  expect(rows[0]).toHaveTextContent(/Question 1 of 8, Today/)
  expect(rows[1]).toHaveTextContent(findLesson('acc-fs-4')!.lesson.title)
  expect(rows[1]).toHaveTextContent(`1 of ${syllabusFor('acc-fs-4').length} understood, Today`)
  expect(list.queryByText('', { selector: '.study-meter' })).not.toBeInTheDocument()
  // Three rows in all, each with its own icon (the mock, the study, then a suggestion), and See all
  expect(list.getAllByRole('button')).toHaveLength(4)
  const icons = list
    .getAllByRole('listitem')
    .map((li) => li.querySelector('svg')?.getAttribute('class'))
  expect(new Set(icons.slice(0, 3)).size).toBe(3)
  expect(list.queryByText(/For you|concepts/)).not.toBeInTheDocument()
  expect(list.getByRole('button', { name: 'See all' })).toBeInTheDocument()
})

test('the study library: in progress, For you and finished, then every session', async () => {
  const user = userEvent.setup()
  for (const c of syllabusFor('acc-fs-1')) recordSessionConcept('acc-fs-1', c.id, 'understood')
  recordSessionConcept('acc-fs-4', syllabusFor('acc-fs-4')[0].id, 'understood')
  window.history.replaceState(null, '', '/sessions')
  render(<App />)
  // The heading says where you are, so the breadcrumb stops at Study
  expect(screen.getByRole('navigation', { name: 'Breadcrumb' })).toHaveTextContent(
    /^AI Coach\/Study(?!\/)/,
  )
  const pick = within(await screen.findByRole('region', { name: 'In progress' }))
  expect(pick.getByRole('button', { name: /^Study/ })).toHaveTextContent(
    `Next: ${syllabusFor('acc-fs-4')[1].title}`,
  )
  const done = within(screen.getByRole('region', { name: 'Finished' }))
  // The whole row is the button: its verb is in its label, with no "Study ·" in front of the date
  const row = done.getByRole('button', { name: /^Open: .*, study session, Today$/ })
  expect(row).toHaveTextContent('Today')
  expect(done.queryByText(/^Study ·/)).not.toBeInTheDocument()
  await user.click(row)
  expect(window.location.pathname).toBe('/sessions/acc-fs-1')
})

test('the study library draws a section only when it has something, and a finished mock reads as its icon, score and date', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/sessions')
  const first = render(<App />)
  // Nothing started or finished: just the suggestions and the library, with no empty-state lines
  await screen.findByRole('region', { name: 'For you' })
  expect(screen.queryByRole('region', { name: 'In progress' })).not.toBeInTheDocument()
  expect(screen.queryByRole('region', { name: 'Finished' })).not.toBeInTheDocument()
  expect(screen.queryByText(/show up here|Nothing to suggest/)).not.toBeInTheDocument()
  first.unmount()

  const mock = startMock(
    { ...DEFAULT_SETUP, mix: 'technical', length: 'quick' },
    'Investment Banking',
    {
      drills: {},
      starred: {},
    },
  )
  mock.done = true
  mock.current = undefined
  mock.rounds[0].answers = [{ number: 'ACC-5', asked: 'q', score: 8, takeaway: '' }]
  saveMock(mock)
  render(<App />)
  const done = within(await screen.findByRole('region', { name: 'Finished' }))
  const row = done.getByRole('button', {
    name: /^See feedback: .*, mock interview, 8\.0\/10 · Today$/,
  })
  // No "Mock ·" in front, no outlined verb: the row is the button, with its score and date
  expect(row).toHaveTextContent('8.0/10 · Today')
  expect(row).not.toHaveTextContent(/Mock ·|See feedback|Open/)
  expect(row.querySelector('.lucide-users-round')).not.toBeNull()
  await user.click(row)
  expect(window.location.pathname).toBe(`/mock-interviews/${mock.id}`)
})

test('Chat voice: the orb and the live transcript above the composer; typing goes to the session', async () => {
  vi.stubGlobal('RTCPeerConnection', class {})
  const sent: Record<string, unknown>[] = []
  const live: { voice?: LiveVoice } = {}
  vi.spyOn(LiveVoice.prototype, 'start').mockImplementation(async function (this: LiveVoice) {
    live.voice = this
    this['send'] = (type: string, fields: Record<string, unknown> = {}) =>
      void sent.push({ type, ...fields })
    this['onEvent']({ type: 'session.started' })
  })
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: true, json: async () => ({ content: 'EBITDA strips out D&A.' }) })),
  )
  const user = userEvent.setup()
  render(<App />)
  await user.click(screen.getByRole('button', { name: 'Start voice conversation' }))
  expect(screen.getByRole('img', { name: 'Listening' })).toBeInTheDocument()
  expect(screen.queryByRole('region', { name: 'Suggestions' })).not.toBeInTheDocument()
  act(() => {
    live.voice!['onEvent']({ type: 'session.input_transcript.delta', delta: 'What is EBITDA?' })
    live.voice!['onEvent']({ type: 'session.output_transcript.delta', delta: 'Earnings before...' })
  })
  const said = within(screen.getByRole('list', { name: 'Voice transcript' }))
  expect(said.getAllByRole('listitem').map((li) => li.textContent)).toEqual([
    'What is EBITDA?',
    'Earnings before...',
  ])
  await user.type(field(), 'And EBIT?{Enter}')
  await waitFor(() =>
    expect(sent).toContainEqual(
      expect.objectContaining({
        type: 'session.commentary.append',
        content: 'EBITDA strips out D&A.',
      }),
    ),
  )
  expect(window.location.pathname).toBe('/coach')
  // Switching ends the session; Study starts its own
  await user.click(tab('Study'))
  expect(sent.map((e) => e.type)).toContain('session.close')
  expect(screen.getByRole('button', { name: 'Start voice conversation' })).toBeInTheDocument()
  vi.restoreAllMocks()
  vi.unstubAllGlobals()
})
