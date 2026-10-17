import { orbState, shown, type LiveVoice, type LiveVoiceSnapshot } from '@/lib/liveVoice'
import { VoiceView } from './VoiceView'

// The orb and the assistant's line (what was actually said), above the pinned composer. The orb
// reads the voice's level itself every frame; nothing here re-renders with the sound.
export function LiveVoiceView({
  voice,
  snapshot,
  line,
  caption = true,
  fit = false,
}: {
  voice: LiveVoice
  snapshot: LiveVoiceSnapshot
  line?: string
  // Off where the live transcript already shows the line (chat).
  caption?: boolean
  fit?: boolean
}) {
  const said = snapshot.transcript.findLast((t) => t.role === 'assistant')?.text
  const blocked = snapshot.error?.code === 'audio'
  return (
    <VoiceView
      fit={fit}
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
