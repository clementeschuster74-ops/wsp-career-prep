import { useEffect, useRef } from 'react'
import { paceOrb, type OrbState } from '@/lib/orb'
import './Orb.css'

// The voice-mode "interviewer": a blue gradient sphere with slow-drifting cloud highlights (`level`
// 0–1 swells it while the student's words are arriving).
export function Orb({
  state,
  level = 0,
  size = 180,
}: {
  state: OrbState
  level?: number
  // px, or any CSS length (the voice view scales it to the screen height)
  size?: number | string
}) {
  const ref = useRef<HTMLDivElement>(null)
  useEffect(() => {
    if (ref.current) paceOrb(ref.current, state)
  }, [state])
  return (
    <div
      role="img"
      aria-label={
        state === 'speaking'
          ? 'Interviewer speaking'
          : state === 'listening'
            ? 'Listening'
            : 'Thinking'
      }
      className="transition-transform duration-300 ease-out"
      style={{ width: size, height: size, transform: `scale(${1 + level * 0.07})` }}
    >
      <div ref={ref} className={`orb orb-${state}`}>
        <span className="orb-cloud orb-cloud-a" />
        <span className="orb-cloud orb-cloud-b" />
        <span className="orb-cloud orb-cloud-c" />
      </div>
    </div>
  )
}
