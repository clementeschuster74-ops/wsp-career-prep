import { useEffect, useRef } from 'react'
import { cn } from '@/lib/utils'

// The voice-mode "interviewer": a blue gradient sphere with slow-drifting cloud highlights.
// speaking = the interviewer is talking (shimmer and pulse); listening = the student is talking
// (slow breathing; `level` 0–1 swells it while words are arriving); thinking = between turns.
export type OrbState = 'speaking' | 'listening' | 'thinking'

// How fast each state runs the breathing loop and the clouds, against their base speeds.
const RATE: Record<OrbState, [orb: number, clouds: number]> = {
  speaking: [2.9, 3],
  listening: [1, 1],
  thinking: [2, 1],
}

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
  // Changing speed from where the loops are, rather than swapping animations, eases the orb from
  // one state into the next.
  useEffect(() => {
    const orb = ref.current
    const [own, clouds] = RATE[state]
    for (const a of orb?.getAnimations?.({ subtree: true }) ?? [])
      a.updatePlaybackRate((a.effect as KeyframeEffect).target === orb ? own : clouds)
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
      <div
        ref={ref}
        className={cn(
          'orb size-full overflow-hidden rounded-full',
          state === 'speaking' && 'orb-speaking',
          state === 'thinking' && 'orb-thinking',
        )}
      >
        <span className="orb-cloud orb-cloud-a" />
        <span className="orb-cloud orb-cloud-b" />
        <span className="orb-cloud orb-cloud-c" />
      </div>
    </div>
  )
}
