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

test('the interview line asks the role, bank and date, and the plan is tailored to them', async () => {
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: false })),
  )
  const { default: userEvent } = await import('@testing-library/user-event')
  const { ROLES } = await import('@/data/curriculum')
  const { setGoals } = await import('@/lib/goals')
  const { setRole } = await import('@/lib/role')
  setRole(ROLES[0])
  setGoals({ interviewDate: null, bank: '', weeklyGoal: 20 })
  const user = userEvent.setup()
  render(<ReportCard />)
  await user.click(screen.getByRole('button', { name: 'Add your interview: role, bank and date' }))
  expect(screen.getByRole('combobox', { name: 'Interviewing for' })).toHaveFocus()
  await user.selectOptions(screen.getByRole('combobox', { name: 'Interviewing for' }), ROLES[1])
  await user.type(screen.getByRole('textbox', { name: /^Bank/ }), '  Goldman Sachs ')
  const date = new Date(Date.now() + 10 * 86_400_000)
  const day = `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`
  await user.type(screen.getByLabelText('Interview date'), day)
  await user.click(screen.getByRole('button', { name: 'Save' }))
  expect(screen.getByText(/^Interview at Goldman Sachs in 10 days/)).toBeInTheDocument()
  expect(JSON.parse(localStorage.getItem('goals')!)).toMatchObject({ bank: 'Goldman Sachs' })
  expect(screen.getByRole('combobox', { name: 'Role' })).toHaveValue(ROLES[1])
})
