import { act, render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { currentProgress, deleteMine, ownQuestion, resetProgress, saveMine } from '@/data/progress'
import { questionByNumber } from '@/data/questions'
import { aiAttempt, type AIAttempt } from '@/lib/drillAI'
import { aiSession, type SessionReply } from '@/lib/sessionAI'
import { DrillPanel } from './DrillPanel'

vi.mock('@/lib/drillAI', () => ({ aiAttempt: vi.fn(), aiChat: vi.fn(), aiExplain: vi.fn() }))
vi.mock('@/lib/sessionAI', () => ({ aiSession: vi.fn() }))

const scored: AIAttempt = {
  quality: 'strong',
  results: ['hit', 'hit', 'hit'],
  notes: ['', '', ''],
  fell_into_trap: false,
  takeaway: '',
  missed: [],
  delivery: 'pass',
  delivery_note: 'You led with the answer.',
  reply: 'Synthetic completed score',
}
function pending<T>() {
  let resolve!: (value: T) => void
  const promise = new Promise<T>((done) => {
    resolve = done
  })
  return { promise, resolve }
}
beforeEach(() => {
  resetProgress()
  vi.resetAllMocks()
})

test('a reset during scoring wins over a late drill result, while a fresh turn still works', async () => {
  const reply = pending<AIAttempt>()
  vi.mocked(aiAttempt).mockReturnValueOnce(reply.promise).mockResolvedValue(scored)
  const user = userEvent.setup()
  render(<DrillPanel question={questionByNumber('ACC-5')!} startMode="chat" onClose={() => {}} />)
  const box = screen.getByRole('textbox', { name: 'Message' })
  await user.type(box, 'Synthetic first answer{Enter}')
  expect(aiAttempt).toHaveBeenCalledTimes(1)
  act(() => resetProgress())
  await act(async () => reply.resolve(scored))
  expect(currentProgress().drills).toEqual({})
  expect(screen.queryByRole('region', { name: 'Drill result' })).not.toBeInTheDocument()
  await user.type(box, 'Synthetic fresh answer{Enter}')
  expect(await screen.findByRole('region', { name: 'Drill result' })).toBeInTheDocument()
  expect(Object.keys(currentProgress().drills)).toHaveLength(1)
})

test('deleting an own question during scoring does not recreate its drill history', async () => {
  const mine = await saveMine({
    q: 'Synthetic question',
    a: 'Synthetic answer',
    keyPoints: ['A', 'B', 'C'],
    difficulty: 'easy',
  })
  const reply = pending<AIAttempt>()
  vi.mocked(aiAttempt).mockReturnValueOnce(reply.promise)
  const user = userEvent.setup()
  render(<DrillPanel question={ownQuestion(mine.id)!} startMode="chat" onClose={() => {}} />)
  await user.type(screen.getByRole('textbox', { name: 'Message' }), 'Synthetic answer{Enter}')
  act(() => deleteMine(mine.id))
  await act(async () => reply.resolve(scored))
  expect(currentProgress().mine[mine.id]).toBeUndefined()
  expect(currentProgress().drills[mine.id]).toBeUndefined()
  expect(screen.queryByRole('region', { name: 'Drill result' })).not.toBeInTheDocument()
})

test.each([false, true])(
  'a reset during study excludes old work and permits a fresh turn (established: %s)',
  async (established) => {
    vi.mocked(aiAttempt).mockResolvedValue(scored)
    const reply = pending<SessionReply>()
    if (established)
      vi.mocked(aiSession).mockResolvedValueOnce({
        reply: 'Synthetic earlier study',
        current: 'earlier',
        updates: [{ concept: 'earlier', status: 'understood' }],
      })
    vi.mocked(aiSession).mockReturnValueOnce(reply.promise)
    const user = userEvent.setup()
    render(<DrillPanel question={questionByNumber('ACC-5')!} startMode="chat" onClose={() => {}} />)
    await user.type(screen.getByRole('textbox', { name: 'Message' }), 'Synthetic answer{Enter}')
    await user.click(await screen.findByRole('button', { name: /^Study the concepts/ }))
    const box = screen.getByRole('textbox', { name: 'Message' })
    if (established) {
      await screen.findByText(/Synthetic earlier study/)
      await user.type(box, 'Synthetic earlier turn{Enter}')
    }
    const priorCalls = established ? 2 : 1
    expect(aiSession).toHaveBeenCalledTimes(priorCalls)
    const previousId = Object.keys(currentProgress().conversations)[0]
    expect(Object.keys(currentProgress().conversations)).toHaveLength(1)
    act(() => resetProgress())
    await act(async () =>
      reply.resolve({
        reply: 'Synthetic late study',
        current: 'done',
        updates: [{ concept: 'synthetic', status: 'understood' }],
      }),
    )
    expect(currentProgress().sessions).toEqual({})
    expect(currentProgress().conversations).toEqual({})
    expect(screen.queryByText(/Synthetic late study/)).not.toBeInTheDocument()
    const fresh = pending<SessionReply>()
    vi.mocked(aiSession).mockReturnValueOnce(fresh.promise)
    await user.type(box, 'Synthetic fresh study turn{Enter}')
    expect(aiSession).toHaveBeenCalledTimes(priorCalls + 1)
    expect(vi.mocked(aiSession).mock.lastCall?.[0]).toMatchObject({
      text: 'Synthetic fresh study turn',
      current: null,
      history: [],
      fromDrill: null,
      status: {},
    })
    const conversation = Object.values(currentProgress().conversations)[0]
    expect(conversation.id).not.toBe(previousId)
    expect(conversation.messages).toEqual([{ from: 'student', text: 'Synthetic fresh study turn' }])
    expect(conversation.current).toBeNull()
    expect(conversation.covered).toEqual([])
    expect(screen.getByText('Synthetic answer')).toBeInTheDocument()
    if (established) expect(screen.getByText(/Synthetic earlier study/)).toBeInTheDocument()
    await act(async () =>
      fresh.resolve({
        reply: 'Synthetic fresh study reply',
        current: 'fresh',
        updates: [{ concept: 'fresh', status: 'understood' }],
      }),
    )
    expect(await screen.findByText('Synthetic fresh study reply')).toBeInTheDocument()
    const saved = Object.values(currentProgress().conversations)
    expect(saved).toHaveLength(1)
    expect(saved[0].messages).toEqual([
      { from: 'student', text: 'Synthetic fresh study turn' },
      { from: 'coach', text: 'Synthetic fresh study reply' },
    ])
    expect(saved[0].covered).toEqual(['fresh'])
    expect(saved[0].current).toBe('fresh')
    expect(Object.values(currentProgress().sessions)[0]).toEqual({
      fresh: expect.objectContaining({ status: 'understood' }),
    })
    expect(currentProgress().drills).toEqual({})
  },
)
