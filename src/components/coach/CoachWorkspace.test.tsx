import { act, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, expect, it, vi } from 'vitest'
import { CoachWorkspace } from './CoachWorkspace'
import { openCoach } from '@/lib/coachBridge'

afterEach(() => {
  vi.useRealTimers()
  vi.unstubAllGlobals()
})

it('rejects foreign and stale readiness, recovers, suspends while hidden, and destroys on unmount', () => {
  vi.useFakeTimers()
  const root = render(<CoachWorkspace view="coach" />)
  const old = screen.getByTitle('Coach workspace') as HTMLIFrameElement
  expect(old).toHaveAttribute('src', `${window.location.origin}/coach/?view=coach`)
  expect(screen.getByRole('status', { name: 'Loading Coach' })).toBeInTheDocument()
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
  expect(screen.getByRole('status')).toBeInTheDocument()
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
  expect(screen.getByRole('status')).toBeInTheDocument()
  fireEvent(
    window,
    new MessageEvent('message', {
      origin: window.location.origin,
      source: frame.contentWindow,
      data: { type: 'wsp-coach-ready' },
    }),
  )
  expect(screen.queryByRole('status')).not.toBeInTheDocument()
  expect(frame).toHaveAttribute('allow', 'microphone')
  expect(frame).not.toHaveAttribute('inert')
  expect(frame).toHaveAttribute('aria-hidden', 'false')
  const post = vi.spyOn(frame.contentWindow!, 'postMessage')
  root.rerender(<CoachWorkspace view="coach" active={false} />)
  expect(frame).not.toBeVisible()
  expect(frame).toHaveAttribute('inert')
  expect(post).toHaveBeenCalledWith(
    { type: 'wsp-coach-visibility', active: false },
    window.location.origin,
  )
  root.rerender(<CoachWorkspace view="coach" />)
  expect(screen.getByTitle('Coach workspace')).toBe(frame)
  expect(frame).toBeVisible()
  expect(post).toHaveBeenCalledWith(
    { type: 'wsp-coach-visibility', active: true },
    window.location.origin,
  )
  root.unmount()
  expect(frame.isConnected).toBe(false)
})

it('posts a pending request once the Coach is ready, exactly once, and keeps unsent text visible', () => {
  vi.useFakeTimers()
  const root = render(<CoachWorkspace view="coach" />)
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
  render(<CoachWorkspace view="coach" />)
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

it('reloads a kept Paper LBO once after other tabs save, never in view, so no save is refused', () => {
  vi.useFakeTimers()
  const root = render(<CoachWorkspace view="paper-lbo" active={false} />)
  const frame = () => screen.getByTitle('Paper LBO workspace') as HTMLIFrameElement
  const ready = () =>
    fireEvent(
      window,
      new MessageEvent('message', {
        origin: window.location.origin,
        source: frame().contentWindow,
        data: { type: 'wsp-coach-ready' },
      }),
    )
  // Another tab's save reaches the frame's own window; its own saves reach only this one.
  const save = (key: string | null, where: Window = frame().contentWindow!) =>
    act(() => where.dispatchEvent(new StorageEvent('storage', { key })))
  ready()
  const kept = frame()
  save('wspPaperLbo.v1', window)
  save('theme')
  act(() => vi.advanceTimersByTime(2000))
  expect(frame()).toBe(kept)

  // Hidden: a burst of keystrokes in another tab reloads it once, a second after the last.
  for (let i = 0; i < 8; i++) {
    save('wspPaperLbo.v1')
    act(() => vi.advanceTimersByTime(300))
  }
  expect(frame()).toBe(kept)
  act(() => vi.advanceTimersByTime(1000))
  const fresh = frame()
  expect(fresh).not.toBe(kept)
  expect(
    screen.getByRole('status', { name: 'Loading Paper LBO', hidden: true }),
  ).toBeInTheDocument()
  ready()
  act(() => vi.advanceTimersByTime(2000))
  expect(frame()).toBe(fresh)

  // In view, it stays stale rather than reload under the student, until they leave it.
  root.rerender(<CoachWorkspace view="paper-lbo" />)
  save('wspPaperLbo.v1')
  act(() => vi.advanceTimersByTime(2000))
  expect(frame()).toBe(fresh)
  root.rerender(<CoachWorkspace view="paper-lbo" active={false} />)
  expect(frame()).not.toBe(fresh)
  root.unmount()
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
  const root = render(<CoachWorkspace view="coach" />)
  expect(screen.getByText(/Start WSP Workspace\.command/)).toBeInTheDocument()
  expect(screen.queryByTitle('Coach workspace')).not.toBeInTheDocument()
  root.unmount()
})
