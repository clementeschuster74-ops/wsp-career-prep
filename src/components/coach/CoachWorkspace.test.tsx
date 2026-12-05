import { act, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, expect, it, vi } from 'vitest'
import { CoachWorkspace } from './CoachWorkspace'
import { openCoach } from '@/lib/coachBridge'

// The app's voice is here, as it is once App has fetched it ahead: the frame starts at once.
beforeAll(() => import('@/lib/coachVoice'))
afterEach(() => {
  vi.useRealTimers()
  vi.unstubAllGlobals()
  vi.doUnmock('@/lib/coachVoice')
})

it('starts the frame once the app’s voice is here, and offers Reconnect when that file fails', async () => {
  const voice = window.wspLiveVoice
  delete window.wspLiveVoice
  vi.doMock('@/lib/coachVoice', () => {
    throw new Error('offline')
  })
  render(<CoachWorkspace />)
  expect(screen.queryByTitle('Coach workspace')).not.toBeInTheDocument()
  expect(screen.getByRole('status')).toHaveTextContent('Loading the Coach')
  expect(await screen.findByRole('heading', { name: 'Coach is not connected' })).toBeVisible()
  expect(screen.queryByTitle('Coach workspace')).not.toBeInTheDocument()

  vi.doUnmock('@/lib/coachVoice')
  fireEvent.click(screen.getByRole('button', { name: 'Reconnect' }))
  expect(await screen.findByTitle('Coach workspace')).toBeInTheDocument()
  window.wspLiveVoice = voice
})

it('rejects foreign and stale readiness, recovers, suspends while hidden, and destroys on unmount', () => {
  vi.useFakeTimers()
  const root = render(<CoachWorkspace />)
  const old = screen.getByTitle('Coach workspace') as HTMLIFrameElement
  expect(old).toHaveAttribute('src', `${window.location.origin}/coach/?view=coach`)
  expect(screen.getByRole('status')).toHaveTextContent('Loading the Coach')
  expect(old).toHaveAttribute('inert')
  expect(old).toHaveAttribute('aria-hidden', 'true')
  fireEvent(
    window,
    new MessageEvent('message', {
      origin: 'https://foreign.test',
      source: old.contentWindow,
      data: { type: 'wsp-coach-ready' },
    }),
  )
  expect(screen.getByRole('status')).toHaveTextContent('Loading the Coach')
  act(() => vi.advanceTimersByTime(15000))
  const oldWindow = old.contentWindow
  fireEvent.click(screen.getByRole('button', { name: 'Reconnect' }))
  const frame = screen.getByTitle('Coach workspace') as HTMLIFrameElement
  fireEvent(
    window,
    new MessageEvent('message', {
      origin: window.location.origin,
      source: oldWindow,
      data: { type: 'wsp-coach-ready' },
    }),
  )
  expect(screen.getByRole('status')).toHaveTextContent('Reconnecting…')
  fireEvent(
    window,
    new MessageEvent('message', {
      origin: window.location.origin,
      source: frame.contentWindow,
      data: { type: 'wsp-coach-ready' },
    }),
  )
  expect(screen.queryByRole('status')).not.toBeInTheDocument()
  expect(frame).toHaveAttribute('allow', 'microphone; clipboard-write; web-share')
  expect(frame).not.toHaveAttribute('inert')
  expect(frame).toHaveAttribute('aria-hidden', 'false')
  const post = vi.spyOn(frame.contentWindow!, 'postMessage')
  root.rerender(<CoachWorkspace active={false} />)
  expect(frame.closest('section')).toHaveAttribute('inert') // out of sight and reach (index.css)
  expect(frame).toHaveAttribute('inert')
  expect(post).toHaveBeenCalledWith(
    { type: 'wsp-coach-visibility', active: false },
    window.location.origin,
  )
  root.rerender(<CoachWorkspace />)
  expect(screen.getByTitle('Coach workspace')).toBe(frame)
  expect(frame).toBeVisible()
  expect(post).toHaveBeenCalledWith(
    { type: 'wsp-coach-visibility', active: true },
    window.location.origin,
  )
  root.unmount()
  expect(frame.isConnected).toBe(false)
})

it('says at once that the Coach is not connected when its frame loads an error page instead', () => {
  render(<CoachWorkspace />)
  const frame = screen.getByTitle('Coach workspace') as HTMLIFrameElement
  act(() => openCoach({ kind: 'ask', text: 'What is WACC?' }))
  // The Coach's own page keeps loading until it says it's ready.
  const adapter = frame.contentDocument!.createElement('script')
  adapter.setAttribute('src', '/coach/embedded.js')
  frame.contentDocument!.append(adapter)
  act(() => frame.dispatchEvent(new Event('load')))
  expect(screen.getByRole('status')).toHaveTextContent('Loading the Coach')
  // Anything else (the local workspace isn't running) fails now, not after 15 seconds.
  adapter.remove()
  act(() => frame.dispatchEvent(new Event('load')))
  expect(screen.getByRole('heading', { name: 'Coach is not connected' })).toBeInTheDocument()
  expect(screen.getByText('What is WACC?')).toBeInTheDocument()
})

it('keeps the not connected screen in place while a retry fails, so it never flashes', () => {
  vi.useFakeTimers()
  render(<CoachWorkspace />)
  act(() => screen.getByTitle('Coach workspace').dispatchEvent(new Event('load')))
  fireEvent.click(screen.getByRole('button', { name: 'Reconnect' }))
  act(() => screen.getByTitle('Coach workspace').dispatchEvent(new Event('load')))
  expect(screen.getByRole('heading', { name: 'Coach is not connected' })).toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Reconnecting…' })).toBeInTheDocument()
  act(() => vi.advanceTimersByTime(600))
  expect(screen.getByRole('button', { name: 'Reconnect' })).toBeInTheDocument()
})

it('posts a pending request once the Coach is ready, exactly once, and keeps unsent text visible', () => {
  vi.useFakeTimers()
  const root = render(<CoachWorkspace />)
  const frame = screen.getByTitle('Coach workspace') as HTMLIFrameElement
  const post = vi.spyOn(frame.contentWindow!, 'postMessage')
  const ready = () =>
    fireEvent(
      window,
      new MessageEvent('message', {
        origin: window.location.origin,
        source: frame.contentWindow,
        data: { type: 'wsp-coach-ready' },
      }),
    )
  const sent = () => post.mock.calls.filter(([data]) => data.type === 'wsp-coach-request')
  act(() => openCoach({ kind: 'ask', text: 'Walk me through a DCF.' }))
  expect(sent()).toHaveLength(0) // still loading
  ready()
  expect(sent()).toEqual([
    [
      { type: 'wsp-coach-request', request: { kind: 'ask', text: 'Walk me through a DCF.' } },
      window.location.origin,
    ],
  ])
  ready() // the frame reloaded
  act(() => frame.dispatchEvent(new Event('load')))
  expect(sent()).toHaveLength(1)
  // Already on the Coach: the request still arrives.
  act(() => openCoach({ kind: 'question', id: 'ACC-12', answerShown: false }))
  expect(sent().at(-1)?.[0].request).toEqual({ kind: 'question', id: 'ACC-12', answerShown: false })
  root.unmount()

  // Never ready: the student sees their message instead of losing it, and it goes once reconnected.
  render(<CoachWorkspace />)
  act(() => openCoach({ kind: 'ask', text: 'What is WACC?' }))
  act(() => vi.advanceTimersByTime(15000))
  expect(screen.getByText('What is WACC?')).toBeInTheDocument()
  fireEvent.click(screen.getByRole('button', { name: 'Reconnect' }))
  const retry = screen.getByTitle('Coach workspace') as HTMLIFrameElement
  const retryPost = vi.spyOn(retry.contentWindow!, 'postMessage')
  fireEvent(
    window,
    new MessageEvent('message', {
      origin: window.location.origin,
      source: retry.contentWindow,
      data: { type: 'wsp-coach-ready' },
    }),
  )
  expect(retryPost).toHaveBeenCalledWith(
    { type: 'wsp-coach-request', request: { kind: 'ask', text: 'What is WACC?' } },
    window.location.origin,
  )
})

it('explains direct-file mode instead of mounting a cross-origin Coach frame', () => {
  const realWindow = window
  vi.stubGlobal(
    'window',
    new Proxy(realWindow, {
      get(target, property) {
        if (property === 'location')
          return { ...target.location, protocol: 'file:', origin: 'null' }
        return Reflect.get(target, property, target)
      },
    }),
  )
  const root = render(<CoachWorkspace />)
  expect(screen.getByText(/Wall Street Prep workspace launcher/)).toBeInTheDocument()
  expect(screen.queryByTitle('Coach workspace')).not.toBeInTheDocument()
  root.unmount()
})

it('waits for a page still arriving on a slow connection, and offers Reconnect once it stops', async () => {
  vi.useFakeTimers()
  const root = render(<CoachWorkspace />)
  const page = (screen.getByTitle('Coach workspace') as HTMLIFrameElement).contentDocument!
  const html = page.appendChild(page.createElement('html'))
  for (const arrived of ['<head>', '<head><script>', '<head><script>…']) {
    html.textContent = arrived
    act(() => vi.advanceTimersByTime(15000))
    expect(screen.getByRole('status')).toHaveTextContent('Loading the Coach')
  }
  // Its script, a file of its own, shows nothing until it is whole: while the page is still
  // loading and the workspace answers, that is a slow download too.
  Object.defineProperty(page, 'readyState', { value: 'interactive', configurable: true })
  const asked = vi.fn().mockResolvedValue({ ok: true })
  vi.stubGlobal('fetch', asked)
  await act(() => vi.advanceTimersByTimeAsync(15000))
  expect(asked).toHaveBeenCalledWith(page.URL, expect.objectContaining({ method: 'HEAD' }))
  expect(screen.getByRole('status')).toHaveTextContent('Loading the Coach')
  // Leaving and returning doesn't start the wait over.
  root.rerender(<CoachWorkspace active={false} />)
  root.rerender(<CoachWorkspace />)
  asked.mockRejectedValue(new TypeError('offline'))
  await act(() => vi.advanceTimersByTimeAsync(15000)) // nothing more came in, and no answer
  expect(screen.getByRole('button', { name: 'Reconnect' })).toBeInTheDocument()
  vi.unstubAllGlobals()
})

it('offers Reconnect when a page that has loaded never says it is ready', () => {
  vi.useFakeTimers()
  render(<CoachWorkspace />)
  const page = (screen.getByTitle('Coach workspace') as HTMLIFrameElement).contentDocument!
  page.appendChild(page.createElement('html')).textContent = 'all of it'
  Object.defineProperty(page, 'readyState', { value: 'complete' })
  act(() => vi.advanceTimersByTime(5000)) // seen
  act(() => vi.advanceTimersByTime(15000))
  expect(screen.getByRole('button', { name: 'Reconnect' })).toBeInTheDocument()
})

it('starts unseen in the background, is shown at once when opened, and tries again if that start failed', () => {
  vi.useFakeTimers()
  const root = render(<CoachWorkspace active={false} />)
  const frame = screen.getByTitle('Coach workspace') as HTMLIFrameElement
  const section = frame.closest('section')!
  // Laid out, so its start-up can paint and opening it is one frame's work, but out of sight and
  // reach until then (`inert`, index.css).
  expect(section).not.toHaveAttribute('hidden')
  expect(section).toHaveAttribute('inert')
  expect(section).toHaveAttribute('data-warming')
  fireEvent(
    window,
    new MessageEvent('message', {
      origin: window.location.origin,
      source: frame.contentWindow,
      data: { type: 'wsp-coach-ready' },
    }),
  )
  expect(section).toHaveAttribute('inert')
  expect(section).not.toHaveAttribute('data-warming')
  root.rerender(<CoachWorkspace />)
  expect(screen.getByTitle('Coach workspace')).toBe(frame) // the same, started frame
  expect(section).not.toHaveAttribute('inert')
  expect(screen.queryByRole('status')).not.toBeInTheDocument()
  root.unmount()

  const again = render(<CoachWorkspace active={false} />)
  act(() => vi.advanceTimersByTime(15000)) // never ready
  expect(screen.getByTitle('Coach workspace').closest('section')).not.toHaveAttribute(
    'data-warming',
  )
  again.rerender(<CoachWorkspace />)
  expect(screen.getByRole('status')).toHaveTextContent('Loading the Coach')
  expect(screen.queryByRole('button', { name: 'Reconnect' })).not.toBeInTheDocument()
})
