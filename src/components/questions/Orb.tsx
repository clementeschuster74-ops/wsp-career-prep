import { cn } from '@/lib/utils'

// The voice-mode "interviewer": a blue gradient sphere with slow-drifting cloud highlights.
// speaking = the interviewer is talking (shimmer and pulse); listening = the student is talking
// (slow breathing; `level` 0–1 swells it while words are arriving); thinking = between turns.
export type OrbState = 'speaking' | 'listening' | 'thinking'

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
        className={cn(
          'orb size-full overflow-hidden rounded-full',
          state === 'speaking' && 'orb-speaking',
          state === 'listening' && 'orb-listening',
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
