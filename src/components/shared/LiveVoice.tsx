import { orbState, shown, type LiveVoice, type LiveVoiceSnapshot } from '@/lib/liveVoice'
import { Orb } from '../questions/Orb'
import { VoiceView } from './VoiceView'

// The orb and the assistant's line (what was actually said), above the pinned composer. The orb
// reads the voice's level itself every frame; nothing here re-renders with the sound.
export function LiveVoiceView({
  voice,
  snapshot,
  line,
  caption = true,
  fit = false,
  speaker = 'Coach',
}: {
  voice: LiveVoice
  snapshot: LiveVoiceSnapshot
  line?: string
  // Off where the live transcript already shows the line (chat).
  caption?: boolean
  fit?: boolean
  // Who is talking: the Coach, or the Interviewer in a mock interview.
  speaker?: string
}) {
  const said = snapshot.transcript.findLast((t) => t.role === 'assistant')?.text
  const blocked = snapshot.error?.code === 'audio'
  return (
    <VoiceView
      fit={fit}
      speaker={speaker}
      line={caption ? shown(said ?? '') || line || '' : undefined}
      phase={snapshot.status === 'connecting' ? 'thinking' : orbState(snapshot.status)}
      level={0}
      getLevel={() => voice.level()}
      muted={snapshot.muted}
      error={blocked ? snapshot.error!.message : null}
      retry="Tap anywhere to try again."
    />
  )
}

// Voice in a conversation that stays on screen (a study session): the app's orb, small in the
// composer's 44px slot before Mute (as in the embedded Chat), and its state for screen readers.
export function LiveVoiceOrb({
  voice,
  snapshot,
}: {
  voice: LiveVoice
  snapshot: LiveVoiceSnapshot
}) {
  const state = orbState(snapshot.status)
  const cue = snapshot.muted
    ? 'Microphone muted'
    : snapshot.status === 'connecting'
      ? ''
      : { speaking: 'Coach speaking', listening: 'Listening…', thinking: 'Thinking…' }[state]
  return (
    <>
      <span className="wsp-composer-orb" aria-hidden="true">
        <Orb
          state={state}
          getLevel={state === 'listening' && !snapshot.muted ? () => voice.level() : undefined}
          size={30}
        />
      </span>
      <span role="status" className="sr-only">
        {cue}
      </span>
    </>
  )
}
