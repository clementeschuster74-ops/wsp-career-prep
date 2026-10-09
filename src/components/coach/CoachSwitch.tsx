import type { CoachTab } from '@/lib/coachMode'
import { rovingTabs } from '@/lib/utils'

const TABS: { id: CoachTab; label: string }[] = [
  { id: 'chat', label: 'Chat' },
  { id: 'sessions', label: 'Sessions' },
]

// The AI Coach's small Chat | Sessions switch: two equal tabs on a Tab Tint track, with a Surface
// pill that slides to the selected one (instant under reduced motion). Self-contained, so a shared
// sliding-indicator primitive can replace it later.
export function CoachSwitch({
  value,
  onChange,
  panelId,
}: {
  value: CoachTab
  onChange: (tab: CoachTab) => void
  // The content the tabs control.
  panelId: string
}) {
  return (
    <div
      role="tablist"
      aria-label="AI Coach"
      className="coach-switch"
      data-tab={value}
      onBlur={rovingTabs.onBlur}
      onKeyDown={(event) => {
        rovingTabs.onKeyDown(event)
        // Selection follows focus, as in a segmented control.
        const focused = (event.target as HTMLElement).closest<HTMLElement>('[role="tab"]')
        const next = document.activeElement?.closest<HTMLElement>('[role="tab"]')
        if (next && next !== focused) next.click()
      }}
    >
      <span className="coach-switch-pill" aria-hidden="true" />
      {TABS.map((tab) => (
        <button
          key={tab.id}
          type="button"
          role="tab"
          aria-selected={tab.id === value}
          aria-controls={panelId}
          tabIndex={tab.id === value ? 0 : -1}
          onClick={() => tab.id !== value && onChange(tab.id)}
        >
          {tab.label}
        </button>
      ))}
    </div>
  )
}
