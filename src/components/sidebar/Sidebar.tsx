import { CoachMark } from '@/components/shared/CoachMark'
import { Menu, MessageSquareText, Minus, Moon, Plus, Search, SquarePen, Sun, X } from 'lucide-react'
import { useEffect, useId, useRef, useState } from 'react'
import wspLogo from '@/assets/wsp-logo.svg'
import wspLogoDark from '@/assets/wsp-logo-dark.svg'
import { useTheme } from '@/lib/theme'
import { PAGES, type Page } from '@/data/nav'
import { cn } from '@/lib/utils'
import { StatusIcon } from '@/components/home/CurriculumSections'
import { useCoachChats } from '@/data/coachChats'
import { useIndicator } from '@/lib/motion'
import { mockHistory, studyHistory } from '@/data/historySearch'
import { useProgress } from '@/data/progress'
import { openCoach } from '@/lib/coachBridge'
import { goTo } from '@/lib/coachMode'
import { useLocation } from '@/lib/router'
import { DemoMenu, showDemo } from './DemoMenu'
import { PAGE_PATH } from '@/lib/routes'

// One conversation in the history: its status (or kind) icon and title, marked when it's open.
function HistoryRow({
  icon,
  title,
  active,
  onClick,
}: {
  icon: React.ReactNode
  title: string
  active?: boolean
  onClick: () => void
}) {
  return (
    <li>
      <button
        type="button"
        aria-current={active || undefined}
        onClick={onClick}
        className={cn(
          'flex h-[30px] w-full items-center gap-2 rounded-md px-2 text-left text-[13px] transition-colors',
          active ? 'bg-row font-medium text-ink-strong' : 'text-ink hover:text-ink-strong',
        )}
      >
        {icon}
        <span className="truncate">{title}</span>
      </button>
    </li>
  )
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

// The theme switch (and, for reviewers, demo progress), pinned below the scrolling history.
function FooterRow({ collapsed }: { collapsed: boolean }) {
  const [theme, setTheme] = useTheme()
  const dark = theme === 'dark'
  return (
    <div className="sidebar-footer" aria-hidden={collapsed} inert={collapsed}>
      <span aria-hidden="true" className="min-w-0 flex-1 truncate text-[13px] text-ink">
        Dark theme
      </span>
      <button
        type="button"
        role="switch"
        aria-checked={dark}
        aria-label="Dark theme"
        onClick={() => setTheme(dark ? 'light' : 'dark')}
        className="relative flex h-6 w-9 shrink-0 items-center rounded-full"
      >
        {/* The 20px track sits in a 24px-tall target */}
        <span className="relative h-5 w-9 rounded-full bg-tab transition-colors">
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
      {showDemo && <DemoMenu />}
    </div>
  )
}

export function Sidebar({
  page,
  onNavigate,
  onOpen,
  onSearch,
  onNewConversation,
}: {
  page: Page
  onNavigate: (page: Page) => void
  onOpen: (lessonId: string) => void
  onSearch: () => void
  onNewConversation: () => void
}) {
  // Live: each list re-renders as progress (or the Coach's chats) change.
  const progress = useProgress()
  const study = studyHistory(progress)
  const mocks = mockHistory(progress)
  const chats = useCoachChats()
  const { path } = useLocation()
  const [mobile, setMobile] = useState(
    () => window.matchMedia?.('(max-width: 900px)').matches ?? false,
  )
  const [collapsed, setCollapsed] = useState(mobile)
  const [resizing, setResizing] = useState(false)
  const sidebarRef = useRef<HTMLElement>(null)
  const toggleRef = useRef<HTMLButtonElement>(null)
  useEffect(() => {
    const media = window.matchMedia?.('(max-width: 900px)')
    const changed = () => {
      setMobile(media?.matches ?? false)
      setResizing(false)
      // Phones start closed; back on a wide screen the sidebar opens again.
      setCollapsed(media?.matches ?? false)
    }
    media?.addEventListener?.('change', changed)
    return () => media?.removeEventListener?.('change', changed)
  }, [])
  useEffect(() => {
    if (!mobile || collapsed) return
    const main = document.querySelector<HTMLElement>('main.app-workspace')
    const wasInert = main?.inert ?? false
    const previousOverflow = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    if (main) main.inert = true
    const keydown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        event.preventDefault()
        setCollapsed(true)
        toggleRef.current?.focus()
      }
      if (event.key !== 'Tab') return
      const controls = [
        ...(sidebarRef.current?.querySelectorAll<HTMLElement>(
          'button:not(:disabled), a[href], input:not(:disabled), select:not(:disabled), [tabindex="0"]',
        ) ?? []),
      ].filter((element) => !element.closest('[inert], [hidden]'))
      const first = controls[0],
        last = controls.at(-1)
      if (event.shiftKey && document.activeElement === first) {
        event.preventDefault()
        last?.focus()
      } else if (!event.shiftKey && document.activeElement === last) {
        event.preventDefault()
        first?.focus()
      }
    }
    document.addEventListener('keydown', keydown)
    return () => {
      if (main) main.inert = wasInert
      document.body.style.overflow = previousOverflow
      document.removeEventListener('keydown', keydown)
    }
  }, [mobile, collapsed])
  const openFromSidebar = (action: () => void) => {
    if (mobile) {
      setCollapsed(true)
      toggleRef.current?.focus()
    }
    action()
  }
  const navigationId = useId()
  const rail = collapsed && !mobile
  // The current page's highlight slides between nav items (the shared indicator, lib/motion), and
  // to the rail's square as it collapses (the list keeps its width, so nothing else resizes).
  const navList = useIndicator<HTMLUListElement>(`${page} ${rail}`, "[aria-current='page']")
  const SidebarToggleIcon = mobile && !collapsed ? X : Menu
  const toggleLabel = mobile
    ? collapsed
      ? 'Menu'
      : 'Close navigation'
    : collapsed
      ? 'Expand sidebar'
      : 'Collapse sidebar'
  const toggle = (
    <button
      ref={toggleRef}
      type="button"
      aria-label={toggleLabel}
      title={mobile ? undefined : toggleLabel}
      aria-expanded={!collapsed}
      aria-controls={navigationId}
      onClick={() => {
        setResizing(
          !mobile && !(window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? true),
        )
        setCollapsed((c) => !c)
      }}
      className="sidebar-toggle flex size-7 shrink-0 items-center justify-center rounded-md text-muted transition-colors hover:bg-tab hover:text-ink"
    >
      <SidebarToggleIcon className="size-6" strokeWidth={1.75} aria-hidden="true" />
      {mobile && (
        <span key={String(collapsed)} className="enter-fade">
          {collapsed ? 'Menu' : 'Close'}
        </span>
      )}
    </button>
  )

  return (
    <aside
      ref={sidebarRef}
      role={mobile && !collapsed ? 'dialog' : undefined}
      aria-modal={mobile && !collapsed ? true : undefined}
      aria-label={mobile && !collapsed ? 'Navigation' : undefined}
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
        <span className="sidebar-logo" aria-hidden={rail}>
          <img src={wspLogo} alt="Wall Street Prep" className="h-[18px] w-auto dark:hidden" />
          <img
            src={wspLogoDark}
            alt="Wall Street Prep"
            className="hidden h-[18px] w-auto dark:block"
          />
        </span>
      </div>

      {/* Collapsed on a wide screen, the nav stays as an icon rail; on a phone it closes. */}
      <div id={navigationId} className="sidebar-body">
        <nav
          aria-label="Main"
          className="sidebar-nav mt-6"
          aria-hidden={mobile && collapsed}
          inert={mobile && collapsed}
        >
          <ul
            ref={navList}
            className="slide-indicator space-y-1.5 before:rounded-lg before:bg-brand-soft"
          >
            {PAGES.map((p) => (
              <li key={p.id}>
                <button
                  type="button"
                  onClick={() => openFromSidebar(() => onNavigate(p.id))}
                  aria-current={page === p.id ? 'page' : undefined}
                  className={cn(
                    'sidebar-link flex h-11 w-full items-center gap-3 rounded-lg px-4 text-left text-[15px] transition-colors',
                    page === p.id
                      ? 'font-semibold text-brand'
                      : 'text-ink hover:bg-row hover:text-ink-strong',
                  )}
                >
                  <span className="flex size-6 shrink-0 items-center justify-center">
                    {p.id === 'coaching' ? (
                      <CoachMark className={cn('size-6', page !== p.id && 'grayscale')} />
                    ) : (
                      <p.icon className="size-5 shrink-0" strokeWidth={1.75} />
                    )}
                  </span>
                  <span className="sidebar-label">{p.label}</span>
                </button>
              </li>
            ))}
          </ul>
        </nav>

        {/* A fresh AI Coach start, ready to type; it stays in the rail as an icon */}
        <div
          className="mt-6 border-t border-sidebar-border pt-5"
          aria-hidden={mobile && collapsed}
          inert={mobile && collapsed}
        >
          <button
            type="button"
            onClick={() => openFromSidebar(onNewConversation)}
            className="sidebar-link flex h-11 w-full items-center gap-3 rounded-lg px-4 text-left text-[15px] text-ink transition-colors hover:bg-row hover:text-ink-strong"
          >
            <span className="flex size-6 shrink-0 items-center justify-center">
              <SquarePen className="size-5 shrink-0" strokeWidth={1.75} aria-hidden="true" />
            </span>
            <span className="sidebar-label">New conversation</span>
          </button>
        </div>

        {/* The student's history, one group per activity, newest first */}
        <div
          className="sidebar-expanded-content sidebar-history pt-4 pb-4"
          aria-hidden={collapsed}
          inert={collapsed}
        >
          {/* Search what's listed below (also ⌘K) */}
          <button
            type="button"
            onClick={() => openFromSidebar(onSearch)}
            className="mb-5 flex h-9 w-full items-center gap-2 rounded-lg border border-sidebar-border px-2.5 text-left text-[12.5px] text-muted transition-colors hover:border-card-border-hover hover:text-ink"
          >
            <Search className="size-3.5 shrink-0" strokeWidth={2} aria-hidden="true" />
            Search history
            <kbd className="ml-auto rounded border border-sidebar-border px-1 font-sans text-[10px] text-muted">
              ⌘K
            </kbd>
          </button>
          <Accordion label="Study sessions" count={study.length}>
            {study.length === 0 ? (
              <Empty>No study sessions yet.</Empty>
            ) : (
              <ul>
                {study.map((item) => (
                  <HistoryRow
                    key={item.id}
                    icon={<StatusIcon status={item.status} size={14} />}
                    title={item.title}
                    active={path === `${PAGE_PATH.coaching}/${item.id}`}
                    onClick={() => openFromSidebar(() => onOpen(item.id))}
                  />
                ))}
              </ul>
            )}
          </Accordion>
          <Accordion label="Mock interviews" count={mocks.length}>
            {mocks.length === 0 ? (
              <Empty>No mock interviews yet.</Empty>
            ) : (
              <ul>
                {mocks.map((m) => {
                  const to = `${PAGE_PATH['mock-interviews']}/${m.id}`
                  return (
                    <HistoryRow
                      key={m.id}
                      icon={<StatusIcon status={m.status} size={14} />}
                      title={m.title}
                      active={path === to}
                      onClick={() => openFromSidebar(() => goTo(to))}
                    />
                  )
                })}
              </ul>
            )}
          </Accordion>
          <Accordion label="Chats" count={chats.length}>
            {chats.length === 0 ? (
              <Empty>No chats yet.</Empty>
            ) : (
              <ul>
                {chats.map((c) => (
                  <HistoryRow
                    key={c.id}
                    icon={
                      <MessageSquareText
                        className="size-3.5 shrink-0 text-icon-muted"
                        strokeWidth={2}
                        aria-hidden="true"
                      />
                    }
                    title={c.title}
                    onClick={() => openFromSidebar(() => openCoach({ kind: 'thread', id: c.id }))}
                  />
                ))}
              </ul>
            )}
          </Accordion>
        </div>
      </div>
      <FooterRow collapsed={collapsed} />
    </aside>
  )
}
