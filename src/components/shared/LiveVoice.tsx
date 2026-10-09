import { useEffect, useState } from 'react'
import { orbState, shown, type LiveVoice, type LiveVoiceSnapshot } from '@/lib/liveVoice'
import { VoiceView } from '../questions/DrillPanel'

// The orb and the assistant's line (what was actually said), above the pinned composer.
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
  const [level, setLevel] = useState(0)
  const live = snapshot.status === 'listening' || snapshot.status === 'speaking'
  useEffect(() => {
    if (!live) return
    const t = setInterval(() => setLevel(voice.level()), 100)
    return () => clearInterval(t)
  }, [voice, live])
  const said = snapshot.transcript.findLast((t) => t.role === 'assistant')?.text
  return (
    <VoiceView
      fit={fit}
      line={caption ? shown(said ?? '') || line : undefined}
      phase={snapshot.status === 'connecting' ? 'thinking' : orbState(snapshot.status)}
      level={live ? level : 0}
      muted={snapshot.muted}
    />
  )
}
