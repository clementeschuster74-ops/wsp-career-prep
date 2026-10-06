import { CoachMark } from '@/components/shared/CoachMark'
import { Plus, Minus, LogOut, Moon, PanelLeft, Search, Sun } from 'lucide-react'
import { useId, useState } from 'react'
import wspLogo from '@/assets/wsp-logo.svg'
import wspLogoDark from '@/assets/wsp-logo-dark.svg'
import {
  CHAPTERS,
  CURRICULA,
  USER_FIRST_NAME,
  USER_LAST_NAME,
  type LessonStatus,
} from '@/data/curriculum'
import { useTheme } from '@/lib/theme'
import { PAGES, type Page } from '@/data/nav'
import { cn } from '@/lib/utils'
import { StatusIcon } from '@/components/home/CurriculumSections'
import { mocksByDate, mockTitle, useProgress } from '@/data/progress'
import { sessionStatus } from '@/data/sessionStatus'
import { navigate } from '@/lib/router'
import { DemoMenu, showDemo } from './DemoMenu'
import { PAGE_PATH } from '@/lib/routes'

type Item = { id: string; title: string; status: LessonStatus }

// Study sessions the student has started (from their progress): in progress first, then
// completed, each in book order.
function recentSessions(progress: ReturnType<typeof useProgress>): Item[] {
  const items = CHAPTERS.flatMap((c) =>
    CURRICULA[c].flatMap((section) =>
      section.lessons
        .map((l): Item => ({ id: l.id, title: l.title, status: sessionStatus(l, progress) }))
        .filter((i) => i.status !== 'not-started'),
    ),
  )
  return [
    ...items.filter((i) => i.status === 'in-progress'),
    ...items.filter((i) => i.status === 'complete'),
  ]
}

function Accordion({
  label,
  count,
  children,
}: {
  label: string
  count: number
  children: React.ReactNode
}) {
  const [open, setOpen] = useState(true)
  const id = useId()
  const ToggleIcon = open ? Minus : Plus
  return (
    <div className="mb-3">
      <button
        type="button"
        aria-expanded={open}
        aria-controls={id}
        onClick={() => setOpen((o) => !o)}
        className="flex h-8 w-full items-center gap-1.5 rounded-lg px-2 text-left text-[12px] font-medium text-muted hover:text-ink"
      >
        <ToggleIcon
          className="size-3.5 shrink-0 text-icon-muted"
          strokeWidth={2}
          aria-hidden="true"
        />
        {label}
        <span className="ml-auto text-muted-faint">{count}</span>
      </button>
      <div
        id={id}
        className="sidebar-history-reveal"
        data-open={open}
        aria-hidden={!open}
        inert={!open}
      >
        <div className="sidebar-history-body">{children}</div>
      </div>
    </div>
  )
}

const Empty = ({ children }: { children: React.ReactNode }) => (
  <p className="px-2 py-1.5 text-[12px] leading-relaxed text-card-body">{children}</p>
)

// The signed-in student, with the theme switch and log out (no auth in the prototype).
function UserRow() {
  const [theme, setTheme] = useTheme()
  const dark = theme === 'dark'
  return (
    <div className="-mx-3 flex h-[68px] shrink-0 items-center gap-2.5 border-t border-sidebar-border px-4">
      <span
        aria-hidden="true"
        className="flex size-7 shrink-0 items-center justify-center rounded-full bg-tab text-[11px] font-semibold text-ink-strong"
      >
        {USER_FIRST_NAME[0]}
        {USER_LAST_NAME[0]}
      </span>
      <span className="min-w-0 flex-1 truncate text-[13px] font-medium text-ink">
        {USER_FIRST_NAME}
      </span>
      <button
        type="button"
        role="switch"
        aria-checked={dark}
        aria-label="Dark theme"
        onClick={() => setTheme(dark ? 'light' : 'dark')}
        className="relative h-5 w-9 shrink-0 rounded-full bg-tab transition-colors"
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
      </button>
      {showDemo && <DemoMenu />}
      <button
        type="button"
        aria-label="Log out"
        title="Log out"
        className="shrink-0 text-ink opacity-50 hover:opacity-100"
      >
        <LogOut className="size-4" strokeWidth={1.75} />
      </button>
    </div>
  )
}

export function Sidebar({
  page,
  onNavigate,
  onOpen,
  onSearch,
}: {
  page: Page
  onNavigate: (page: Page) => void
  onOpen: (lessonId: string) => void
  onSearch: () => void
}) {
  const progress = useProgress()
  const recent = recentSessions(progress)
  const mocks = mocksByDate(progress)
  const [collapsed, setCollapsed] = useState(false)
  const [resizing, setResizing] = useState(false)
  const navigationId = useId()
  const toggle = (
    <button
      type="button"
      aria-label={collapsed ? 'Expand sidebar' : 'Collapse sidebar'}
      aria-expanded={!collapsed}
      aria-controls={navigationId}
      onClick={() => {
        setResizing(!(window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? true))
        setCollapsed((c) => !c)
      }}
      className="flex size-7 shrink-0 items-center justify-center rounded-md text-muted transition-colors hover:bg-tab hover:text-ink"
    >
      <PanelLeft className="size-[17px]" strokeWidth={1.75} />
    </button>
  )

  return (
    <aside
      className="app-sidebar sidebar-frame sticky top-0 flex h-screen shrink-0 flex-col border-r border-sidebar-border bg-sidebar pt-5"
      data-collapsed={collapsed}
      data-resizing={resizing}
      onTransitionCancel={(event) => {
        if (
          event.target === event.currentTarget &&
          event.propertyName === 'width' &&
          (window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? true)
        )
          setResizing(false)
      }}
      onTransitionEnd={(event) => {
        if (event.target === event.currentTarget && event.propertyName === 'width')
          setResizing(false)
      }}
    >
      {/* Toggle lines up with the nav icons below, and the logo with their labels */}
      <div className="sidebar-brand flex h-8 shrink-0 items-center gap-2">
        {toggle}
        <span className="sidebar-logo" aria-hidden={collapsed}>
          <img src={wspLogo} alt="Wall Street Prep" className="h-[18px] w-auto dark:hidden" />
          <img
            src={wspLogoDark}
            alt="Wall Street Prep"
            className="hidden h-[18px] w-auto dark:block"
          />
        </span>
      </div>

      <div
        id={navigationId}
        className="sidebar-expanded-content"
        aria-hidden={collapsed}
        inert={collapsed}
      >
        <nav aria-label="Main" className="mt-6">
          <ul className="space-y-1">
            {PAGES.map((p) => (
              <li key={p.id}>
                <button
                  type="button"
                  onClick={() => onNavigate(p.id)}
                  aria-current={page === p.id ? 'page' : undefined}
                  className={cn(
                    'sidebar-link flex h-10 w-full items-center gap-3 rounded-lg px-3 text-left text-[14px] transition-colors',
                    page === p.id
                      ? 'bg-brand-soft font-semibold text-brand'
                      : 'text-ink hover:bg-row hover:text-ink-strong',
                  )}
                >
                  <span className="flex size-6 shrink-0 items-center justify-center">
                    {p.id === 'mock-interviews' ? (
                      <CoachMark className={cn('size-6', page !== p.id && 'grayscale')} />
                    ) : (
                      <p.icon className="size-[17px] shrink-0" strokeWidth={1.75} />
                    )}
                  </span>
                  {p.label}
                </button>
              </li>
            ))}
          </ul>
        </nav>

        {/* The student's recent work, one accordion per activity */}
        <div className="mt-6 -mr-3 min-h-0 flex-1 overflow-y-auto border-t border-sidebar-border pt-5 pr-3 pb-4">
          {/* Search what's listed below (also ⌘K) */}
          <button
            type="button"
            onClick={onSearch}
            className="mb-5 flex h-9 w-full items-center gap-2 rounded-lg border border-sidebar-border px-2.5 text-left text-[12.5px] text-muted transition-colors hover:border-card-border-hover hover:text-ink"
          >
            <Search className="size-3.5 shrink-0" strokeWidth={2} />
            Search history
            <kbd className="ml-auto rounded border border-sidebar-border px-1 font-sans text-[10px] text-muted">
              ⌘K
            </kbd>
          </button>
          <Accordion label="Study Sessions" count={recent.length}>
            {recent.length === 0 ? (
              <Empty>No study sessions yet.</Empty>
            ) : (
              <ul>
                {recent.map((item) => (
                  <li key={item.id}>
                    <button
                      type="button"
                      onClick={() => onOpen(item.id)}
                      className="flex h-[30px] w-full items-center gap-2 px-2 text-left text-[13px] text-ink hover:text-ink-strong"
                    >
                      <StatusIcon status={item.status} size={14} />
                      <span className="truncate">{item.title}</span>
                    </button>
                  </li>
                ))}
              </ul>
            )}
          </Accordion>
          <Accordion label="Mock Interviews" count={mocks.length}>
            {mocks.length === 0 ? (
              <Empty>No mock interviews yet.</Empty>
            ) : (
              <ul>
                {mocks.slice(0, 8).map((m) => (
                  <li key={m.id}>
                    <button
                      type="button"
                      onClick={() => navigate(`${PAGE_PATH['mock-interviews']}/${m.id}`)}
                      className="flex h-[30px] w-full items-center gap-2 px-2 text-left text-[13px] text-ink hover:text-ink-strong"
                    >
                      <StatusIcon status={m.done ? 'complete' : 'in-progress'} size={14} />
                      <span className="truncate">{mockTitle(m)}</span>
                    </button>
                  </li>
                ))}
              </ul>
            )}
          </Accordion>
        </div>
        <UserRow />
      </div>
    </aside>
  )
}
