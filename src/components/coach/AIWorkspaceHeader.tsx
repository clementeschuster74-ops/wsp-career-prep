import { AI_MODES, type Page } from '@/data/nav'
import { goToPage } from '@/lib/lastPlace'
import { RolePicker } from '@/components/shared/RolePicker'
import { CoachMark } from '@/components/shared/CoachMark'

export function AIWorkspaceHeader({ page }: { page: Page }) {
  return (
    <header className="ai-workspace-header">
      <div className="ai-workspace-heading">
        <h1 className="flex items-center gap-3"><CoachMark />AI Coach</h1>
        <RolePicker />
      </div>
      <nav aria-label="AI Coach modes" className="ai-workspace-modes" data-mode={AI_MODES.findIndex(mode => mode.id === page)}>
        {AI_MODES.map((mode) => (
          <button
            key={mode.id}
            type="button"
            aria-current={page === mode.id ? 'page' : undefined}
            onClick={() => page !== mode.id && goToPage(mode.id, page)}
          >
            {mode.label}
          </button>
        ))}
      </nav>
    </header>
  )
}
