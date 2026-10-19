import { Profiler } from 'react'
import { act, render, screen } from '@testing-library/react'
import { Orb } from './Orb'
import { VoiceView } from '../shared/VoiceView'
import { LiveVoiceView } from '../shared/LiveVoice'
import { LiveVoice } from '@/lib/liveVoice'

// A manual animation-frame clock: each step() is one frame, 16ms after the last.
const frames = () => {
  let queue: FrameRequestCallback[] = []
  let now = 0
  vi.stubGlobal('requestAnimationFrame', (cb: FrameRequestCallback) => queue.push(cb))
  vi.stubGlobal('cancelAnimationFrame', () => {
    queue = []
  })
  return (count = 1) => {
    for (let i = 0; i < count; i++) {
      const run = queue
      queue = []
      now += 16
      act(() => run.forEach((cb) => cb(now)))
    }
  }
}
const scaleOf = () => Number(screen.getByRole('img').style.getPropertyValue('--orb-level'))

afterEach(() => vi.unstubAllGlobals())

test('the orb eases toward the level every frame without re-rendering', () => {
  const step = frames()
  let level = 0
  let renders = 0
  render(
    <Profiler id="orb" onRender={() => renders++}>
      <Orb state="listening" getLevel={() => level} />
    </Profiler>,
  )
  const mounted = renders
  step(3)
  expect(scaleOf()).toBe(0)
  level = 1
  step(1)
  const first = scaleOf()
  step(1)
  const second = scaleOf()
  expect(first).toBeGreaterThan(0.1)
  expect(second).toBeGreaterThan(first)
  expect(second).toBeLessThan(1)
  step(30)
  expect(scaleOf()).toBeGreaterThan(0.99)
  // ...and back down, slower than it rose
  level = 0
  step(1)
  expect(scaleOf()).toBeGreaterThan(0.7)
  step(60)
  expect(scaleOf()).toBe(0)
  expect(renders).toBe(mounted)
})

test('a level prop drives the same smoothed variable', () => {
  const step = frames()
  const { rerender } = render(<Orb state="listening" level={0} />)
  rerender(<Orb state="listening" level={0.5} />)
  step(40)
  expect(scaleOf()).toBeCloseTo(0.5, 2)
})

test('the orb does not move with the voice under reduced motion', () => {
  const step = frames()
  vi.stubGlobal('matchMedia', (query: string) => ({ matches: query.includes('reduce') }))
  render(<Orb state="listening" getLevel={() => 1} />)
  step(10)
  expect(screen.getByRole('img').style.getPropertyValue('--orb-level')).toBe('')
})

test('the orb shows its state to anyone who cannot see the animation', () => {
  render(<Orb state="thinking" />)
  expect(screen.getByRole('img')).toHaveAttribute('data-state', 'thinking')
})

test('the voice view keeps room for the interviewer line before it arrives', () => {
  const { container, rerender } = render(
    <VoiceView fit line="" phase="listening" level={0} muted={false} />,
  )
  const caption = () => container.querySelector('p[tabindex]')!
  expect(caption()).toHaveClass('min-h-[4.5lh]')
  rerender(
    <VoiceView
      fit
      line={'A long question. '.repeat(20)}
      phase="listening"
      level={0}
      muted={false}
    />,
  )
  expect(caption()).toHaveClass('min-h-[4.5lh]')
  // No caption at all (chat shows the transcript instead): nothing reserved
  rerender(<VoiceView fit phase="listening" level={0} muted={false} />)
  expect(caption()).toBeNull()
})

test('the live voice view draws the orb from the engine every frame, not from React state', () => {
  const step = frames()
  const voice = new LiveVoice()
  let level = 0
  voice.level = () => level
  let renders = 0
  const snapshot = { ...voice.getSnapshot(), status: 'listening' as const }
  render(
    <Profiler id="view" onRender={() => renders++}>
      <LiveVoiceView voice={voice} snapshot={snapshot} />
    </Profiler>,
  )
  const mounted = renders
  level = 0.8
  step(40)
  expect(scaleOf()).toBeCloseTo(0.8, 2)
  expect(renders).toBe(mounted)
})

test('blocked sound is shown in the voice view with how to fix it', () => {
  const voice = new LiveVoice()
  const snapshot = {
    ...voice.getSnapshot(),
    status: 'listening' as const,
    error: { code: 'audio' as const, message: 'Sound is blocked.' },
  }
  render(<LiveVoiceView voice={voice} snapshot={snapshot} />)
  expect(screen.getByRole('alert')).toHaveTextContent('Sound is blocked.')
  expect(screen.getByRole('status')).toHaveTextContent('Tap anywhere to try again.')
})
