// The voice orb's states and pace (its look is Orb.css), shared by Orb.tsx and the Resume Builder's
// Coach, which has no React. speaking = the coach is talking (shimmer and pulse); listening = the
// student is talking (slow breathing); thinking = between turns.
export type OrbState = 'speaking' | 'listening' | 'thinking'

// How fast each state runs the breathing loop and the clouds, against their base speeds.
const RATE: Record<OrbState, [orb: number, clouds: number]> = {
  speaking: [2.9, 3],
  listening: [1, 1],
  thinking: [2, 1],
}

// Changing speed from where the loops are, rather than swapping animations, eases the orb from one
// state into the next.
export function paceOrb(orb: HTMLElement, state: OrbState) {
  const [own, clouds] = RATE[state]
  for (const a of orb.getAnimations?.({ subtree: true }) ?? [])
    a.updatePlaybackRate((a.effect as KeyframeEffect).target === orb ? own : clouds)
}
