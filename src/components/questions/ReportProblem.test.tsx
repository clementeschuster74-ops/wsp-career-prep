import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { questionByNumber } from '@/data/questions'
import { ReportDialog } from './ReportProblem'

const respond = (status: number, body: unknown) =>
  vi.fn(async () => new Response(JSON.stringify(body), { status }))

afterEach(() => vi.unstubAllGlobals())

const fill = async () => {
  const user = userEvent.setup()
  render(<ReportDialog question={questionByNumber('ACC-3')!} onClose={() => {}} />)
  await user.click(screen.getByRole('radio', { name: 'Unclear explanation' }))
  await user.type(screen.getByRole('textbox', { name: /Note/ }), 'Second sentence is confusing')
  await user.click(screen.getByRole('button', { name: 'Send' }))
}

test('a report goes to the Coach service in its shape, and says sent only when accepted', async () => {
  const fetch = respond(201, { status: 'accepted', acceptedAt: '2026-10-09T12:00:00.000Z' })
  vi.stubGlobal('fetch', fetch)
  await fill()
  expect(await screen.findByRole('status')).toHaveTextContent('Report sent.')
  const [url, init] = fetch.mock.calls[0] as unknown as [string, RequestInit]
  expect(url).toBe('/coach-api/question-reports')
  const body = JSON.parse(init.body as string)
  expect(body).toMatchObject({
    protocolVersion: 1,
    report: {
      targetType: 'question',
      targetId: 'ACC-3',
      reason: 'unclear',
      details: 'Second sentence is confusing',
      reportCatalogVersion: expect.stringMatching(/^sha256:[0-9a-f]{64}$/),
    },
    client: { application: 'wsp-interview-prep' },
  })
  expect((init.headers as Record<string, string>)['Idempotency-Key']).toBe(
    body.report.clientSubmissionId,
  )
})

test('a server without reporting set up gets an honest failure, not a success', async () => {
  vi.stubGlobal('fetch', respond(503, { status: 'retryable', code: 'provider_failure' }))
  await fill()
  expect(await screen.findByRole('alert')).toHaveTextContent(
    'Couldn’t send the report. Reporting isn’t available here right now.',
  )
  expect(screen.queryByText(/Report sent/)).not.toBeInTheDocument()
})
