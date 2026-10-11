import {
  CalendarClock,
  CalendarDays,
  ChevronUp,
  GraduationCap,
  Moon,
  Sun,
  Target,
  type LucideIcon,
} from 'lucide-react'
import { useEffect, useId, useRef, useState, type ReactNode } from 'react'
import { ROLES, type Role } from '@/data/curriculum'
import { useDismiss } from '@/components/shared/ActionMenu'
import { interviewLine, useGoals } from '@/lib/goals'
import { exit } from '@/lib/motion'
import { setRole, useRole } from '@/lib/role'
import { STUDENT_INITIALS, STUDENT_JOINED, STUDENT_NAME, STUDENT_SCHOOL } from '@/lib/student'
import { useTheme } from '@/lib/theme'
import { cn } from '@/lib/utils'

// The student at the foot of the sidebar: their initials, name and role. It opens a card above it,
// as wide as the sidebar, with what they're preparing for (the role, and the interview once it's set
// on Progress), when they joined and their school, the role
// to switch to (the app's one role setting, as on Progress), and the theme.
export function ProfileMenu() {
  const role = useRole()
  const goals = useGoals()
  const [open, setOpen] = useState(false)
  const rootRef = useRef<HTMLDivElement>(null)
  const buttonRef = useRef<HTMLButtonElement>(null)
  const panelRef = useRef<HTMLDivElement>(null)
  const panelId = useId()
  const close = (refocus: boolean) => {
    exit(panelRef.current, () => setOpen(false))
    if (refocus) buttonRef.current?.focus()
  }
  useDismiss(open, rootRef, close)
  // Opening moves focus into the card, to the role picked.
  useEffect(() => {
    if (open) panelRef.current?.querySelector<HTMLElement>('input:checked')?.focus()
  }, [open])
  return (
    <div ref={rootRef} className="min-w-0 flex-1">
      <button
        ref={buttonRef}
        type="button"
        aria-expanded={open}
        aria-controls={open ? panelId : undefined}
        aria-label={`${STUDENT_NAME}, ${role}: profile and settings`}
        onClick={() => (open ? close(false) : setOpen(true))}
        className="profile-button"
      >
        <Avatar />
        <span className="min-w-0 flex-1 text-left">
          <span className="block truncate text-[13px] font-medium text-ink-strong">
            {STUDENT_NAME}
          </span>
          <span className="block truncate text-[12px] text-muted">{role}</span>
        </span>
        <ChevronUp
          aria-hidden="true"
          strokeWidth={1.75}
          className={cn(
            'size-4 shrink-0 text-icon-muted transition-transform',
            !open && 'rotate-180',
          )}
        />
      </button>
      {open && (
        <div
          ref={panelRef}
          id={panelId}
          role="dialog"
          aria-label="Profile and settings"
          className="profile-card"
        >
          <div className="flex items-center gap-3">
            <Avatar large />
            <p className="min-w-0 truncate text-[15px] font-semibold text-ink-strong">
              {STUDENT_NAME}
            </p>
          </div>
          <ul className="mt-3 space-y-1.5 text-[13px] text-card-body">
            <Detail icon={Target}>Preparing for {role}</Detail>
            {goals.interviewDate && (
              <Detail icon={CalendarClock}>{interviewLine(goals.interviewDate, goals.bank)}</Detail>
            )}
            <Detail icon={CalendarDays}>Joined {STUDENT_JOINED}</Detail>
            <Detail icon={GraduationCap}>{STUDENT_SCHOOL}</Detail>
          </ul>
          <div
            role="radiogroup"
            aria-labelledby={`${panelId}-roles`}
            className="profile-card-section"
          >
            <p id={`${panelId}-roles`} className="text-[13px] font-semibold text-ink-strong">
              Preparing for
            </p>
            <p className="mt-0.5 text-[12.5px] leading-snug text-muted">
              Questions, your plan and Progress follow this role.
            </p>
            <div className="mt-2">
              {ROLES.map((r) => (
                <label key={r} className="profile-option">
                  <input
                    type="radio"
                    name={`${panelId}-role`}
                    checked={r === role}
                    onChange={() => setRole(r as Role)}
                  />
                  {r}
                </label>
              ))}
            </div>
          </div>
          <div className="profile-card-section flex items-center justify-between gap-3">
            <span aria-hidden="true" className="text-[13px] font-semibold text-ink-strong">
              Dark theme
            </span>
            <ThemeSwitch />
          </div>
        </div>
      )}
    </div>
  )
}

// One line about the student, with a muted icon.
function Detail({ icon: Icon, children }: { icon: LucideIcon; children: ReactNode }) {
  return (
    <li className="flex items-center gap-2">
      <Icon aria-hidden="true" className="size-4 shrink-0 text-icon-muted" strokeWidth={1.75} />
      <span className="min-w-0">{children}</span>
    </li>
  )
}

function Avatar({ large = false }: { large?: boolean }) {
  return (
    <span
      aria-hidden="true"
      className={cn(
        'flex shrink-0 items-center justify-center rounded-full bg-tab font-semibold text-ink-strong',
        large ? 'size-10 text-[14px]' : 'size-8 text-[12px]',
      )}
    >
      {STUDENT_INITIALS}
    </span>
  )
}

// Light or dark, with a sun or moon on the knob; the 20px track sits in a 44px-tall target.
function ThemeSwitch() {
  const [theme, setTheme] = useTheme()
  const dark = theme === 'dark'
  return (
    <button
      type="button"
      role="switch"
      aria-checked={dark}
      aria-label="Dark theme"
      onClick={() => setTheme(dark ? 'light' : 'dark')}
      className="relative flex h-11 w-11 shrink-0 items-center justify-end rounded-full"
    >
      <span
        className={cn(
          'relative h-5 w-9 rounded-full transition-colors',
          dark ? 'bg-brand' : 'bg-tab',
        )}
      >
        <span
          className={cn(
            'absolute top-0.5 left-0.5 flex size-4 items-center justify-center rounded-full bg-surface text-icon-muted shadow-sm transition-transform',
            dark && 'translate-x-4',
          )}
        >
          {dark ? (
            <Moon className="size-2.5" strokeWidth={2.5} />
          ) : (
            <Sun className="size-2.5" strokeWidth={2.5} />
          )}
        </span>
      </span>
    </button>
  )
}
