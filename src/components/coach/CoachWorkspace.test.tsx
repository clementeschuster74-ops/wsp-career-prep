import { act, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, expect, it, vi } from 'vitest'
import { CoachWorkspace } from './CoachWorkspace'

afterEach(() => {
  vi.useRealTimers()
  vi.unstubAllGlobals()
})

it('rejects foreign and stale readiness, recovers, and destroys the frame when leaving Coach', () => {
  vi.useFakeTimers()
  const root = render(<CoachWorkspace view="coach" />)
  const old = screen.getByTitle('Coach workspace') as HTMLIFrameElement
  expect(old).toHaveAttribute('src', `${window.location.origin}/coach/?view=coach`)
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
  root.unmount()
  expect(frame.isConnected).toBe(false)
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
