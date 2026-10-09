import { act, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, expect, test, vi } from 'vitest'
import { loadDemoProgress } from '@/data/demo'
import { resetProgress, useProgress } from '@/data/progress'
import { HOVER_SETTLE, Practice } from './Practice'

function Page() {
  return <Practice progress={useProgress()} />
}

afterEach(() => {
  vi.useRealTimers()
  vi.restoreAllMocks()
})

test('a day’s label shows only once the pointer settles on it; focus shows it at once', () => {
  resetProgress()
  // jsdom lays nothing out; the label hides itself when its day isn't shown.
  vi.spyOn(HTMLElement.prototype, 'offsetParent', 'get').mockReturnValue(document.body)
  vi.useFakeTimers()
  render(<Page />)
  const days = screen.getAllByRole('button', { name: /: no practice$/ })
  const tip = () => screen.queryByText(/ — \d+$/)
  fireEvent.mouseEnter(days[0])
  act(() => vi.advanceTimersByTime(HOVER_SETTLE - 50))
  expect(tip()).toBeNull()
  // A new square restarts the wait
  fireEvent.mouseEnter(days[1])
  act(() => vi.advanceTimersByTime(HOVER_SETTLE - 50))
  expect(tip()).toBeNull()
  act(() => vi.advanceTimersByTime(50))
  expect(tip()).not.toBeNull()
  // Leaving the grid hides it at once
  fireEvent.mouseLeave(screen.getByRole('group', { name: 'Practice by day' }))
  expect(tip()).toBeNull()
  // Keyboard focus doesn't wait
  fireEvent.focus(days[2])
  expect(tip()).not.toBeNull()
})

test('the range and view come back with the history entry, as after Back from a question', () => {
  loadDemoProgress('Investment Banking')
  const { unmount } = render(<Page />)
  fireEvent.click(screen.getByRole('button', { name: 'All time' }))
  fireEvent.click(screen.getByRole('tab', { name: 'Topics' }))
  unmount()
  render(<Page />)
  expect(screen.getByRole('button', { name: 'All time' })).toHaveAttribute('aria-pressed', 'true')
  expect(screen.getByRole('tab', { name: 'Topics' })).toHaveAttribute('aria-selected', 'true')
  window.history.replaceState(null, '')
})
