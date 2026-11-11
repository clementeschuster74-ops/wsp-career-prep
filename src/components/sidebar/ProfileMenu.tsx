import {
  CalendarClock,
  CalendarDays,
  ChartColumn,
  ChevronUp,
  MessageSquareText,
  Moon,
  Sun,
  Briefcase,
  UserRound,
  X,
  type LucideIcon,
} from 'lucide-react'
import { useEffect, useId, useRef, useState, type ReactNode } from 'react'
import { ReportDialog } from '@/components/questions/ReportProblem'
import { OWNER_FLAG } from '@/lib/analytics'
import { ROLES, type Role } from '@/data/curriculum'
import { useDismiss } from '@/lib/dismiss'
import { navigate } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { interviewLine, useGoals } from '@/lib/goals'
import { exit } from '@/lib/motion'
import { setRole, useRole } from '@/lib/role'
import { initials, STUDENT_JOINED, useStudentName } from '@/lib/student'
import { useTheme } from '@/lib/theme'
import { cn } from '@/lib/utils'

// The student at the foot of the sidebar: their initials, name and role. It opens a card above it,
// as wide as the sidebar (on phones, the whole screen, with its own Close), with what they're preparing for (the role, and the interview once it's set
// on Progress) and when they joined, the role
// to switch to (the app's one role setting, as on Progress), the theme, and Send feedback (about
// anything in the app; a question's Report a problem is on its card), whose dialog opens over the card,
// with what usage is recorded; for the owner (a browser that signed in to it, or their own computer),
// the command center.
export function ProfileMenu() {
  const role = useRole()
  const goals = useGoals()
  const name = useStudentName()
  // With no name given, a generic label (and an icon for initials), never a stand-in person
  const shown = name || 'Your profile'
  const [open, setOpen] = useState(false)
  const [reporting, setReporting] = useState(false)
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
        aria-label={`${shown}, ${role}: profile and settings`}
        onClick={() => (open ? close(false) : setOpen(true))}
        className="profile-button"
      >
        <Avatar name={name} />
        <span className="min-w-0 flex-1 text-left">
          <span className="block text-[13px] font-medium break-words text-ink-strong">{shown}</span>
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
          <button
            type="button"
            className="profile-card-close"
            aria-label="Close profile"
            title="Close profile"
            onClick={() => close(true)}
          >
            <X aria-hidden="true" className="size-5" strokeWidth={1.75} />
          </button>
          <div className="flex items-center gap-3">
            <Avatar name={name} large />
            <p className="min-w-0 text-[16px] font-semibold break-words text-ink-strong">{shown}</p>
          </div>
          <ul className="mt-3.5 space-y-2 text-[14px] text-card-body">
            <Detail icon={Briefcase}>Preparing for {role}</Detail>
            {goals.interviewDate && (
              <Detail icon={CalendarClock}>{interviewLine(goals.interviewDate, goals.bank)}</Detail>
            )}
            <Detail icon={CalendarDays}>Joined {STUDENT_JOINED}</Detail>
          </ul>
          <div
            role="radiogroup"
            aria-labelledby={`${panelId}-roles`}
            className="profile-card-section"
          >
            <p id={`${panelId}-roles`} className="text-[14px] font-semibold text-ink-strong">
              Preparing for
            </p>
            <p className="mt-0.5 text-[13px] leading-snug text-muted">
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
            <span aria-hidden="true" className="text-[14px] font-semibold text-ink-strong">
              Dark theme
            </span>
            <ThemeSwitch />
          </div>
          <div className="profile-card-section">
            {owner() && (
              <button
                type="button"
                className="profile-action"
                onClick={() => {
                  close(false)
                  navigate(PAGE_PATH['command-center'])
                }}
              >
                <ChartColumn
                  aria-hidden="true"
                  className="size-4 shrink-0 text-icon-muted"
                  strokeWidth={1.75}
                />
                Command center
              </button>
            )}
            <button type="button" className="profile-action" onClick={() => setReporting(true)}>
              <MessageSquareText
                aria-hidden="true"
                className="size-4 shrink-0 text-icon-muted"
                strokeWidth={1.75}
              />
              Send feedback
            </button>
            <p className="mt-1 text-[13px] leading-snug text-muted">
              Wall Street Prep sees your name, role and practice (pages, time and results) to follow
              your progress, never your notes or answers.
            </p>
          </div>
        </div>
      )}
      {reporting && <ReportDialog onClose={() => setReporting(false)} />}
    </div>
  )
}

const owner = () => {
  try {
    return (
      !!localStorage.getItem(OWNER_FLAG) || ['127.0.0.1', 'localhost'].includes(location.hostname)
    )
  } catch {
    return false
  }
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

function Avatar({ name, large = false }: { name: string; large?: boolean }) {
  return (
    <span
      aria-hidden="true"
      className={cn(
        'flex shrink-0 items-center justify-center rounded-full bg-tab font-semibold text-ink-strong',
        large ? 'size-10 text-[14px]' : 'size-8 text-[12px]',
      )}
    >
      {name ? (
        initials(name)
      ) : (
        <UserRound className={large ? 'size-5' : 'size-4'} strokeWidth={1.75} />
      )}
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
