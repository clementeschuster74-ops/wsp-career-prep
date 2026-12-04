import { act, render, screen } from '@testing-library/react'
import { resetProgress } from '@/data/progress'
import { syllabusFor } from '@/data/syllabus'
import { SessionView } from './SessionView'

// The tutor's reply arriving as it is written (server/request.ts): the test holds the stream open
// and sends one line at a time.
const syllabus = syllabusFor('acc-fs-3')
let send: (line: object | null) => void
beforeEach(() => {
  resetProgress()
  vi.stubGlobal('fetch', async () => {
    const encoder = new TextEncoder()
    return new Response(
      new ReadableStream({
        start(controller) {
          send = (line) =>
            line
              ? controller.enqueue(encoder.encode(JSON.stringify(line) + '\n'))
              : controller.close()
        },
      }),
      { headers: { 'Content-Type': 'application/x-ndjson' } },
    )
  })
})
afterEach(() => vi.unstubAllGlobals())

test('the tutor’s words show as they are written, then become the message without arriving twice', async () => {
  render(<SessionView session={{ kind: 'lesson', lessonId: 'acc-fs-3' }} />)
  // Only the typing mark until the first words exist.
  const mark = await screen.findByRole('status', { name: 'Coach is typing' })
  expect(mark).not.toHaveAttribute('data-speaker')
  await vi.waitFor(() => expect(send).toBeDefined())
  await act(async () => send({ text: 'Welcome. Why is ' }))
  const writing = await screen.findByText('Welcome. Why is')
  // On screen as the coach's message; a screen reader still has only "Coach is typing".
  expect(writing).toHaveAttribute('aria-hidden', 'true')
  expect(writing.closest('[role=status]')).toHaveAttribute('data-speaker', 'coach')
  await act(async () => send({ text: 'depreciation non-cash?' }))
  expect(await screen.findByText('Welcome. Why is depreciation non-cash?')).toBeInTheDocument()
  const reply = 'Welcome. Why is depreciation non-cash?'
  await act(async () => {
    send({ done: { reply, current: syllabus[0].id, updates: [] } })
    send(null)
  })
  await vi.waitFor(() => expect(screen.queryByRole('status')).not.toBeInTheDocument())
  const message = screen.getByText(reply)
  expect(message).toHaveAttribute('data-speaker', 'coach')
  expect(message).not.toHaveAttribute('aria-hidden')
  // Its words were already there: it doesn't animate in again.
  expect(message).not.toHaveClass('enter-message')
})

test('words from a reply that fails are taken back, and the scripted opener stands in', async () => {
  render(<SessionView session={{ kind: 'lesson', lessonId: 'acc-fs-3' }} />)
  await screen.findByRole('status', { name: 'Coach is typing' })
  await vi.waitFor(() => expect(send).toBeDefined())
  await act(async () => send({ text: 'Half a rep' }))
  await screen.findByText('Half a rep')
  await act(async () => {
    send({ error: 'ai_unavailable' })
    send(null)
  })
  await vi.waitFor(() => expect(screen.queryByRole('status')).not.toBeInTheDocument())
  expect(screen.queryByText(/Half a rep/)).not.toBeInTheDocument()
  expect(document.querySelectorAll('[data-speaker=coach]').length).toBeGreaterThan(0)
})
