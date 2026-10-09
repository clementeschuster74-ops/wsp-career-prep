import { X } from 'lucide-react'
import { COACH_MODES, type CoachMode } from '@/lib/coachMode'

// A mode added to the AI Coach composer, beside the field: removing it returns to Ask.
export function ModeChip({ mode, onRemove }: { mode: CoachMode; onRemove: () => void }) {
  const m = COACH_MODES[mode]
  return (
    <span className="coach-mode-chip">
      <m.icon className="size-4 shrink-0 text-brand" strokeWidth={2} aria-hidden="true" />
      {/* A narrow composer has room for the short name only */}
      <span className="coach-mode-name">{m.name}</span>
      <span className="coach-mode-short" aria-hidden="true">
        {m.name.split(' ')[0]}
      </span>
      <button
        type="button"
        aria-label={`Remove ${m.name}`}
        title={`Remove ${m.name}`}
        onClick={onRemove}
      >
        <X className="size-3.5" strokeWidth={2.25} aria-hidden="true" />
      </button>
    </span>
  )
}

// Inside a conversation the mode is set; the composer shows it where the chip would be.
export function ModeLabel({ mode }: { mode: CoachMode }) {
  const m = COACH_MODES[mode]
  return (
    <span className="coach-mode-label" title="The mode is set for this conversation">
      <m.icon className="size-4" strokeWidth={2} aria-hidden="true" />
      <span className="sr-only">Mode: </span>
      {m.name}
    </span>
  )
}
