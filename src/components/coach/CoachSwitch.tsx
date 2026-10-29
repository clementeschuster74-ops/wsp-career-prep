import type { CoachTab } from '@/lib/coachMode'
import { useIndicator } from '@/lib/motion'
import { rovingTabs } from '@/lib/utils'

const TABS: { id: CoachTab; label: string }[] = [
  { id: 'chat', label: 'Chat' },
  { id: 'sessions', label: 'Study' },
]

// The AI Coach's small Chat | Study switch: a slider of two equal tabs, the selected one raised by
// the shared sliding indicator (.coach-switch in index.css).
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
  const pill = useIndicator<HTMLDivElement>(value)
  return (
    <div
      ref={pill}
      role="tablist"
      aria-label="AI Coach"
      className="coach-switch slide-indicator"
      onBlur={rovingTabs.onBlur}
      onKeyDown={(event) => {
        rovingTabs.onKeyDown(event)
        // Selection follows focus, as in a segmented control.
        const focused = (event.target as HTMLElement).closest<HTMLElement>('[role="tab"]')
        const next = document.activeElement?.closest<HTMLElement>('[role="tab"]')
        if (next && next !== focused) next.click()
      }}
    >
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
