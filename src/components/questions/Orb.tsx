import { useEffect, useRef } from 'react'
import { paceOrb, type OrbState } from '@/lib/orb'
import './Orb.css'

// The voice-mode "interviewer": a blue gradient sphere with slow-drifting cloud highlights. It
// swells (Orb.css, `--orb-level`) while the student's words are arriving: `getLevel` is read every
// animation frame and eased toward (quick up, slower down), so the swell follows speech without
// re-rendering anything; `level` is the same for a caller that only has a number.
const RISE_MS = 50
const FALL_MS = 150

export function Orb({
  state,
  level = 0,
  getLevel,
  size = 180,
}: {
  state: OrbState
  level?: number
  getLevel?: () => number
  // px, or any CSS length (the voice view scales it to the screen height)
  size?: number | string
}) {
  const ref = useRef<HTMLDivElement>(null)
  const wrap = useRef<HTMLDivElement>(null)
  const source = useRef<() => number>(() => 0)
  useEffect(() => {
    source.current = getLevel ?? (() => level)
  })
  useEffect(() => {
    if (ref.current) paceOrb(ref.current, state)
  }, [state])
  useEffect(() => {
    const el = wrap.current
    // Under reduced motion the orb holds still (Orb.css), so there is nothing to drive.
    if (!el || window.matchMedia?.('(prefers-reduced-motion: reduce)').matches) return
    let value = 0
    let last = 0
    let frame = 0
    const step = (now: number) => {
      const target = Math.min(1, Math.max(0, source.current()))
      const ms = last ? Math.min(now - last, 100) : 16
      last = now
      value += (target - value) * (1 - Math.exp(-ms / (target > value ? RISE_MS : FALL_MS)))
      if (Math.abs(target - value) < 0.002) value = target
      const next = value.toFixed(3)
      if (el.style.getPropertyValue('--orb-level') !== next)
        el.style.setProperty('--orb-level', next)
      frame = requestAnimationFrame(step)
    }
    frame = requestAnimationFrame(step)
    return () => cancelAnimationFrame(frame)
  }, [])
  return (
    <div
      ref={wrap}
      role="img"
      aria-label={
        state === 'speaking'
          ? 'Interviewer speaking'
          : state === 'listening'
            ? 'Listening'
            : 'Thinking'
      }
      data-state={state}
      className="orb-level"
      style={{ width: size, height: size }}
    >
      <div ref={ref} className={`orb orb-${state}`}>
        <span className="orb-cloud orb-cloud-a" />
        <span className="orb-cloud orb-cloud-b" />
        <span className="orb-cloud orb-cloud-c" />
      </div>
    </div>
  )
}
