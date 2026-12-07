import { FilterMenu } from '@/components/FilterMenu'
import { ROLES, priorityFor, type Chapter, type Role } from '@/data/curriculum'

const LABEL = { high: 'high priority', medium: 'medium priority', low: 'lower priority' } as const

// "Preparing for [role ▾] · Valuation is a high priority for Investment Banking interviews."
// Priorities come from the Red Book's role table.
export function RolePriority({
  role,
  onRoleChange,
  chapter,
}: {
  role: Role
  onRoleChange: (r: Role) => void
  chapter: Chapter
}) {
  const priority = priorityFor(role, chapter)
  return (
    <div className="flex flex-wrap items-center gap-x-2 gap-y-1 text-[12.5px] text-card-body">
      <span className="flex items-center gap-0.5">
        Preparing for
        <FilterMenu
          label="Preparing for"
          options={ROLES.map((r) => ({ value: r, label: r }))}
          value={role}
          onChange={onRoleChange}
          emphasize
        />
      </span>
      <span aria-hidden="true">·</span>
      <span>
        {priority === 'varies' ? (
          <>
            Industry questions are <span className="font-medium text-ink-strong">very likely</span>{' '}
            if you&apos;re interviewing with an industry coverage group.
          </>
        ) : (
          <>
            {chapter} is a <span className="font-medium text-ink-strong">{LABEL[priority]}</span>{' '}
            for {role} interviews.
          </>
        )}
      </span>
    </div>
  )
}
