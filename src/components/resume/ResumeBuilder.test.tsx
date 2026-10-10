import { act, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, expect, it, vi } from 'vitest'
import { ResumeBuilder } from './ResumeBuilder'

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
  expect(reconnected.closest('section')).toHaveAttribute('hidden')
  view.rerender(<ResumeBuilder active />)
  expect(screen.getByTitle('Resume Builder workspace')).toBe(reconnected)
  expect(reconnected.closest('section')).not.toHaveAttribute('hidden')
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
    expect(screen.getByText(/Start WSP Workspace\.command/)).toBeInTheDocument()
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
    expect(screen.queryByText(/Start WSP Workspace\.command/)).not.toBeInTheDocument()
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
