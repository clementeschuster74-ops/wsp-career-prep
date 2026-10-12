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
  vi.clearAllMocks()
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

test('a reset during the study handoff cannot restore concepts or its conversation', async () => {
  vi.mocked(aiAttempt).mockResolvedValue(scored)
  const reply = pending<SessionReply>()
  vi.mocked(aiSession).mockReturnValueOnce(reply.promise)
  const user = userEvent.setup()
  render(<DrillPanel question={questionByNumber('ACC-5')!} startMode="chat" onClose={() => {}} />)
  await user.type(screen.getByRole('textbox', { name: 'Message' }), 'Synthetic answer{Enter}')
  await user.click(await screen.findByRole('button', { name: /^Study the concepts/ }))
  expect(aiSession).toHaveBeenCalledTimes(1)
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
})
