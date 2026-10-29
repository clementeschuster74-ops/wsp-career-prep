import { ChevronDown } from 'lucide-react'
import { ROLES, type Role } from '@/data/curriculum'
import { setRole, useRole } from '@/lib/role'

// The role the app is tailored to, at the top right of the pages it tailors: just the select
// (named "Role"), no label beside it. It's one setting for the whole app: changing it on any page
// changes it everywhere.
export function RolePicker() {
  const role = useRole()
  return (
    <div className="role-picker flex shrink-0 items-center">
      <span className="relative">
        <select
          aria-label="Role"
          value={role}
          onChange={(e) => setRole(e.target.value as Role)}
          className="min-h-11 cursor-pointer appearance-none items-center rounded-lg border border-control-border bg-surface py-2 pr-9 pl-3 text-[14px] leading-5 font-medium text-ink-strong hover:bg-row"
        >
          {ROLES.map((r) => (
            <option key={r}>{r}</option>
          ))}
        </select>
        <ChevronDown
          className="pointer-events-none absolute top-1/2 right-2.5 size-4 -translate-y-1/2 text-icon-muted"
          strokeWidth={1.75}
          aria-hidden="true"
        />
      </span>
    </div>
  )
}
