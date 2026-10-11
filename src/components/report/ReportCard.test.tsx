import { render, screen, within } from '@testing-library/react'
import { expect, test, vi } from 'vitest'
import { ReportCard } from './ReportCard'

const panel = () => within(screen.getByRole('region', { name: 'Recommended next step' }))

test('without AI the recommended next step is the rule-based one, with no reason', async () => {
  const ask = vi.fn(async () => ({ ok: false }))
  vi.stubGlobal('fetch', ask)
  render(<ReportCard />)
  expect(panel().getByText(/^Practice /)).toBeInTheDocument()
  await vi.waitFor(() => expect(ask).toHaveBeenCalledWith('/api/plan/next', expect.anything()), {
    timeout: 3000,
  })
  expect(panel().getByText(/^Practice /)).toBeInTheDocument()
  expect(panel().queryByText(/Picked by AI/)).not.toBeInTheDocument()
})

test('the AI’s pick replaces it, with its reason under the step', async () => {
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({
      ok: true,
      json: async () => ({ id: 'mock:new', reason: 'You haven’t tried a mock interview yet.' }),
    })),
  )
  render(<ReportCard />)
  expect(panel().getByText(/^Practice /)).toBeInTheDocument()
  expect(
    await panel().findByText('Run a mock interview', {}, { timeout: 3000 }),
  ).toBeInTheDocument()
  expect(panel().getByText(/You haven’t tried a mock interview yet\./)).toHaveTextContent(
    /· Picked by AI$/,
  )
  expect(panel().getByRole('button', { name: 'Start' })).toBeInTheDocument()
})
