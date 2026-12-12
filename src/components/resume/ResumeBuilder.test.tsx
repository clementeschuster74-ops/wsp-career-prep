import { act, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, expect, it, vi } from 'vitest'
import { ResumeBuilder } from './ResumeBuilder'

vi.mock('@/data/plan', () => ({ saveGoals: vi.fn() }))

afterEach(() => vi.useRealTimers())

it('keeps the editor mounted between sections, trusts only its own ready message, and offers recovery', () => {
  vi.useFakeTimers()
  const view = render(<ResumeBuilder active />)
  const frame = screen.getByTitle('Resume Builder workspace') as HTMLIFrameElement
  expect(frame).toHaveAttribute('src', `${window.location.origin}/resume-builder/?theme=light`)
  fireEvent(
    window,
    new MessageEvent('message', {
      origin: 'https://foreign.test',
      source: frame.contentWindow,
      data: { type: 'wsp-resume-ready' },
    }),
  )
  expect(screen.getByText('Opening Resume Builder…')).toBeInTheDocument()
  act(() => vi.advanceTimersByTime(15000))
  expect(screen.getByRole('button', { name: 'Reconnect' })).toBeInTheDocument()
  fireEvent.click(screen.getByRole('button', { name: 'Reconnect' }))
  const reconnected = screen.getByTitle('Resume Builder workspace') as HTMLIFrameElement
  fireEvent(
    window,
    new MessageEvent('message', {
      origin: window.location.origin,
      source: reconnected.contentWindow,
      data: { type: 'wsp-resume-ready' },
    }),
  )
  expect(screen.queryByRole('status')).not.toBeInTheDocument()
  const post = vi.spyOn(reconnected.contentWindow!, 'postMessage')
  view.rerender(<ResumeBuilder active={false} />)
  expect(post).toHaveBeenCalledWith(
    { type: 'wsp-workspace-active', active: false },
    window.location.origin,
  )
  expect(screen.getByTitle('Resume Builder workspace')).toBe(reconnected)
  expect(reconnected.closest('section')).toHaveAttribute('inert') // out of sight and reach (index.css)
  view.rerender(<ResumeBuilder active />)
  expect(screen.getByTitle('Resume Builder workspace')).toBe(reconnected)
  expect(reconnected.closest('section')).not.toHaveAttribute('inert')
})

it('keeps the frame unseen while it switches to the view it was opened on', () => {
  vi.useFakeTimers()
  const view = render(<ResumeBuilder active={false} />)
  const frame = screen.getByTitle('Resume Builder workspace') as HTMLIFrameElement
  const section = frame.closest('section')!
  const says = (data: object) =>
    fireEvent(
      window,
      new MessageEvent('message', {
        origin: window.location.origin,
        source: frame.contentWindow,
        data,
      }),
    )
  says({ type: 'wsp-resume-ready' })
  const post = vi.spyOn(frame.contentWindow!, 'postMessage')
  const asked = () =>
    post.mock.calls.findLast(([message]) => message.type === 'wsp-resume-navigate')![0].requestId
  view.rerender(<ResumeBuilder active view="networking" />)
  expect(section).toHaveAttribute('data-held') // started on resumes: they never show first
  expect(screen.getByRole('status')).toHaveTextContent('Opening Networking')
  // Left and opened on resumes before it answered: it may be on either view until it answers that.
  const first = asked()
  view.rerender(<ResumeBuilder active={false} view="networking" />)
  view.rerender(<ResumeBuilder active view="resume" />)
  expect(section).toHaveAttribute('data-held')
  says({ type: 'wsp-resume-view', view: 'networking', requestId: first })
  expect(section).toHaveAttribute('data-held')
  says({ type: 'wsp-resume-view', view: 'resume', requestId: asked() })
  expect(section).not.toHaveAttribute('data-held')
  expect(screen.queryByRole('status')).not.toBeInTheDocument()
  view.rerender(<ResumeBuilder active={false} />)
  view.rerender(<ResumeBuilder active view="networking" />)
  expect(section).toHaveAttribute('data-held')
  says({ type: 'wsp-resume-view', view: 'networking', requestId: asked() })
  expect(section).not.toHaveAttribute('data-held')
  // Between its two views in place, and back on the view it was left on: nothing to hide.
  view.rerender(<ResumeBuilder active view="resume" />)
  expect(section).not.toHaveAttribute('data-held')
  says({ type: 'wsp-resume-view', view: 'resume', requestId: asked() })
  view.rerender(<ResumeBuilder active={false} />)
  view.rerender(<ResumeBuilder active view="resume" />)
  expect(section).not.toHaveAttribute('data-held')
  // An editor that never answers shows as it is after two seconds.
  view.rerender(<ResumeBuilder active={false} />)
  view.rerender(<ResumeBuilder active view="networking" />)
  expect(section).toHaveAttribute('data-held')
  act(() => vi.advanceTimersByTime(2000))
  expect(section).not.toHaveAttribute('data-held')
  // The answer given inside the frame is applied as it is given, not when its posted copy arrives:
  // the frame is shown before this call returns, with nothing left to flush.
  frame.contentDocument!.write('<script src="embedded.mjs"></script>') // the module's page
  fireEvent.load(frame)
  says({ type: 'wsp-resume-view', view: 'networking', requestId: asked() })
  view.rerender(<ResumeBuilder active={false} view="networking" />)
  view.rerender(<ResumeBuilder active view="resume" />)
  expect(section).toHaveAttribute('data-held')
  const answer = (detail: object) =>
    frame.contentWindow!.dispatchEvent(new CustomEvent('wsp-resume-view', { detail }))
  answer({ view: 'resume', requestId: asked() - 1 }) // an older request's answer
  expect(section).toHaveAttribute('data-held')
  answer({ view: 'resume', requestId: asked() })
  expect(section).not.toHaveAttribute('data-held')
  // A posted copy that arrives late says nothing about the view the frame shows now.
  says({ type: 'wsp-resume-view', view: 'networking', requestId: asked() - 1 })
  view.rerender(<ResumeBuilder active={false} />)
  view.rerender(<ResumeBuilder active view="resume" />)
  expect(section).not.toHaveAttribute('data-held')
})

it('shows recovery as soon as the editor reports a startup failure', () => {
  render(<ResumeBuilder active />)
  const frame = screen.getByTitle('Resume Builder workspace') as HTMLIFrameElement
  fireEvent(
    window,
    new MessageEvent('message', {
      origin: window.location.origin,
      source: frame.contentWindow,
      data: { type: 'wsp-resume-failed' },
    }),
  )
  expect(screen.getByRole('button', { name: 'Reconnect' })).toBeInTheDocument()
})

it('explains direct-file mode immediately instead of mounting an unreachable frame', () => {
  const realWindow = window
  const fileWindow = new Proxy(realWindow, {
    get(target, property) {
      if (property === 'location') return { ...target.location, protocol: 'file:', origin: 'null' }
      return Reflect.get(target, property, target)
    },
  })
  vi.stubGlobal('window', fileWindow)
  let rendered: ReturnType<typeof render> | undefined
  try {
    rendered = render(<ResumeBuilder active />)
    expect(screen.getByText(/Wall Street Prep workspace launcher/)).toBeInTheDocument()
    expect(screen.queryByTitle('Resume Builder workspace')).not.toBeInTheDocument()
  } finally {
    rendered?.unmount()
    vi.unstubAllGlobals()
  }
})

it('switches the retained editor to Networking and ignores an old navigation reply', () => {
  const root = render(<ResumeBuilder active />)
  const frame = screen.getByTitle('Resume Builder workspace') as HTMLIFrameElement
  const post = vi.spyOn(frame.contentWindow!, 'postMessage')
  root.rerender(<ResumeBuilder active view="networking" />)
  const request = post.mock.calls.find(([message]) => message.type === 'wsp-resume-navigate')![0]
  expect(request.view).toBe('networking')
  expect(screen.getByTitle('Resume Builder workspace')).toBe(frame)
  const reply = (requestId: number) =>
    fireEvent(
      window,
      new MessageEvent('message', {
        origin: window.location.origin,
        source: frame.contentWindow,
        data: { type: 'wsp-resume-view', view: 'resume', requestId },
      }),
    )
  reply(request.requestId - 1)
  expect(window.location.pathname).toBe('/')
  expect(screen.getByText('Opening Networking…')).toBeInTheDocument()
  reply(request.requestId)
  expect(window.location.pathname).toBe('/resume-builder')
  expect(screen.queryByRole('status')).not.toBeInTheDocument()
})

it('offers hosted recovery without local-launcher instructions', () => {
  vi.useFakeTimers()
  const realWindow = window
  vi.stubGlobal(
    'window',
    new Proxy(realWindow, {
      get(target, property) {
        if (property === 'location') return { protocol: 'https:', origin: 'https://career.example' }
        return Reflect.get(target, property, target)
      },
    }),
  )
  let root: ReturnType<typeof render> | undefined
  try {
    root = render(<ResumeBuilder active />)
    act(() => vi.advanceTimersByTime(15000))
    expect(screen.queryByText(/Wall Street Prep workspace launcher/)).not.toBeInTheDocument()
    expect(screen.getByRole('link', { name: 'Open editor directly' })).toHaveAttribute(
      'href',
      'https://career.example/resume-builder/',
    )
    expect(screen.getByText(/saved work is unchanged/)).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'Reconnect' })).toBeInTheDocument()
  } finally {
    root?.unmount()
    vi.unstubAllGlobals()
  }
})

it('sets the Progress interview date only from its own editor, for a real date not in the past', async () => {
  const { saveGoals } = await import('@/data/plan')
  render(<ResumeBuilder active />)
  const frame = screen.getByTitle('Resume Builder workspace') as HTMLIFrameElement
  const post = vi.spyOn(frame.contentWindow!, 'postMessage')
  const day = (offset: number) => {
    const date = new Date()
    date.setDate(date.getDate() + offset)
    return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`
  }
  const send = (
    data: object,
    source: MessageEventSource | null = frame.contentWindow,
    origin = window.location.origin,
  ) =>
    fireEvent(
      window,
      new MessageEvent('message', {
        origin,
        source,
        data: { type: 'wsp-resume-interview-date', company: 'Example Bank', ...data },
      }),
    )
  send({ date: day(10) }, window)
  send({ date: day(10) }, frame.contentWindow, 'https://foreign.test')
  send({ date: '2027-02-30' })
  send({ date: day(-1) })
  send({ date: day(10), company: '  ' })
  await new Promise((resolve) => setTimeout(resolve, 0))
  expect(saveGoals).not.toHaveBeenCalled()

  send({ date: day(0), company: `  ${'B'.repeat(80)}  ` })
  await vi.waitFor(() => expect(saveGoals).toHaveBeenCalledTimes(1))
  const [before, next] = vi.mocked(saveGoals).mock.calls[0]
  expect(next).toEqual({ ...before, interviewDate: day(0), bank: 'B'.repeat(60) })
  expect(post).toHaveBeenCalledWith(
    { type: 'wsp-interview-date-saved', date: day(0) },
    window.location.origin,
  )
})

it("waits while the editor's files keep arriving after its page has loaded, and offers Reconnect once they stop", () => {
  vi.useFakeTimers()
  render(<ResumeBuilder active />)
  const frame = screen.getByTitle('Resume Builder workspace') as HTMLIFrameElement
  const page = frame.contentDocument!
  page.appendChild(page.createElement('html')).innerHTML = '<script src="embedded.mjs"></script>'
  let files = 0
  let requests = 0 // the editor's own fetches: not part of the download
  frame.contentWindow!.performance.getEntriesByType = () =>
    Array.from({ length: files + requests }, (_, i) => ({
      initiatorType: i < files ? 'script' : 'fetch',
    })) as unknown as PerformanceEntryList
  Object.defineProperty(page, 'readyState', { value: 'complete' })
  act(() => frame.dispatchEvent(new Event('load')))
  // Measured on slow 4G: the page has loaded at 15 seconds, its code is all in at 30.
  for (files of [48, 61, 80]) {
    act(() => vi.advanceTimersByTime(15000))
    expect(screen.getByText('Opening Resume Builder…')).toBeInTheDocument()
  }
  requests = 5
  act(() => vi.advanceTimersByTime(15000)) // nothing more came in
  expect(screen.getByRole('button', { name: 'Reconnect' })).toBeInTheDocument()
})

it('starts unseen in the background and is shown at once when opened', () => {
  const root = render(<ResumeBuilder active={false} />)
  const frame = screen.getByTitle('Resume Builder workspace') as HTMLIFrameElement
  const section = frame.closest('section')!
  // Laid out, so its start-up can measure and paint and opening it is one frame's work, but out
  // of sight and reach until then (`inert`, index.css).
  expect(section).not.toHaveAttribute('hidden')
  expect(section).toHaveAttribute('inert')
  expect(section).toHaveAttribute('data-warming')
  fireEvent(
    window,
    new MessageEvent('message', {
      origin: window.location.origin,
      source: frame.contentWindow,
      data: { type: 'wsp-resume-ready' },
    }),
  )
  expect(section).not.toHaveAttribute('data-warming')
  root.rerender(<ResumeBuilder active />)
  expect(screen.getByTitle('Resume Builder workspace')).toBe(frame)
  expect(section).not.toHaveAttribute('inert')
  expect(screen.queryByRole('status')).not.toBeInTheDocument()
})
