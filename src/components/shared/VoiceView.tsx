import { cn } from '@/lib/utils'
import type { OrbState } from '@/lib/orb'
import { Orb } from '../questions/Orb'

// Voice-mode steps: the interviewer talking, the student talking, between turns, or nothing heard.
export type VoicePhase = 'speaking' | 'listening' | 'thinking' | 'missed'

// Voice mode above the composer, quiet as a call: the orb shows who is talking, the interviewer's
// line sits under it as a muted caption (for a quiet speaker, a noisy room, or reading along), and
// one short line covers only what the orb can't (listening, muted, nothing heard, a mic error).
// Screen readers hear every change through that line. Mute and end live in the composer below,
// always in view: the orb shrinks on short screens (and the page or mock stage scrolls, with the
// composer pinned, only when even a small orb doesn't fit). In a fixed-height stage (`fit`, the mock
// interview) it takes exactly the room left; on the drill's scrolling page it follows screen height.
// Where the interviewer's line is shown (`line` given, even before it arrives) its room is kept, so
// the orb never resizes as the line grows.
export function VoiceView({
  autoFocus = false,
  fit = false,
  line,
  phase,
  level,
  getLevel,
  onDone,
  muted,
  error,
  retry = 'Turn the mic on to try again.',
  speaker = 'Interviewer',
}: {
  autoFocus?: boolean
  fit?: boolean
  line?: string
  phase: VoicePhase
  level: number
  // Read every animation frame instead of `level` when given (the orb eases to it without
  // re-rendering this view).
  getLevel?: () => number
  // Ends the answer from the orb; without it (GPT-Live hears the end itself) the orb is just a picture.
  onDone?: () => void
  muted: boolean
  error?: string | null
  // What to do about `error`, shown as the status line.
  retry?: string
  // Who the orb is: the Interviewer (drills, mock interviews) or the Coach.
  speaker?: string
}) {
  const orbState: OrbState =
    phase === 'speaking' ? 'speaking' : phase === 'listening' ? 'listening' : 'thinking'
  const hearing = phase === 'listening' && !muted
  const canEnd = hearing && !!onDone
  const cue = muted
    ? 'Microphone muted'
    : error
      ? retry
      : {
          speaking: `${speaker} speaking`,
          listening: 'Listening…',
          thinking: 'Thinking…',
          missed: `Didn’t catch that. ${retry}`,
        }[phase]
  return (
    <div className="flex min-h-min flex-1 flex-col items-center px-6 pt-2 pb-2">
      <div
        className={cn(
          'flex w-full flex-1 items-end justify-center',
          // The drill grows to hold the full orb; the mock's fixed stage shrinks it to fit
          fit ? '[container-type:size] min-h-10' : 'min-h-min',
        )}
      >
        <button
          type="button"
          autoFocus={autoFocus}
          aria-label={canEnd ? 'I’m done answering' : speaker}
          onClick={canEnd ? () => onDone!() : undefined}
          className={cn('rounded-full', !canEnd && 'cursor-default')}
        >
          <Orb
            state={orbState}
            level={hearing ? level : 0}
            getLevel={hearing ? getLevel : undefined}
            size={fit ? 'min(180px, 100cqh)' : 'clamp(64px, 22dvh, 180px)'}
          />
        </button>
      </div>

      {line !== undefined && (
        <p
          // Focusable so a long line can be scrolled from the keyboard. A longer line fades at either
          // edge instead of being cut mid-line; at its start and end the text clears the fades.
          tabIndex={0}
          className="mt-[clamp(4px,2dvh,16px)] max-h-[4.5lh] min-h-[4.5lh] w-full max-w-[64ch] shrink-0 overflow-y-auto [mask-image:linear-gradient(transparent,#000_0.5lh,#000_calc(100%-1lh),transparent)] pt-[0.5lh] pb-[1lh] text-center text-[14px] leading-[1.5] text-muted"
        >
          {line}
        </p>
      )}

      {/* Keeps its line when the cue is for screen readers only, so nothing jumps as it shows */}
      <div className="mt-1 min-h-lh w-full shrink-0 text-center text-[14px]">
        {error && (
          <p role="alert" className="text-level-hard">
            {error}
          </p>
        )}
        <p
          role="status"
          className={cn(
            phase === 'missed' && !muted ? 'text-ink-strong' : 'text-muted',
            !muted && !error && (phase === 'speaking' || phase === 'thinking') && 'sr-only',
          )}
        >
          {/* Each new cue fades in over the last */}
          <span key={cue} className="enter-fade">
            {cue}
          </span>
        </p>
      </div>
    </div>
  )
}
