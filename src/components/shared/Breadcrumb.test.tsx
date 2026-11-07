import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { expect, test, vi } from 'vitest'
import { Breadcrumb } from './Breadcrumb'

test('Opened from Home, the back chevron goes back there; otherwise to Study', async () => {
  const user = userEvent.setup()
  const back = vi.spyOn(window.history, 'back').mockImplementation(() => {})
  window.history.replaceState({ fromHome: true }, '', '/sessions/x')
  const { unmount } = render(<Breadcrumb mode="study" current="Valuation Approaches" />)
  await user.click(screen.getByRole('button', { name: 'Back to Home' }))
  expect(back).toHaveBeenCalledOnce()
  unmount()

  window.history.replaceState(null, '', '/sessions/x')
  render(<Breadcrumb mode="study" current="Valuation Approaches" />)
  expect(screen.getByRole('button', { name: 'Back to Study' })).toBeInTheDocument()
  back.mockRestore()
})
