import { CoachMark } from '@/components/shared/CoachMark'
import { Menu, Moon, Sun, X } from 'lucide-react'
import { useEffect, useId, useRef, useState } from 'react'
import wspLogo from '@/assets/wsp-logo.svg'
import wspLogoDark from '@/assets/wsp-logo-dark.svg'
import { useTheme } from '@/lib/theme'
import { PAGES, type Page } from '@/data/nav'
import { cn } from '@/lib/utils'
import { DemoMenu, showDemo } from './DemoMenu'

// The theme switch (and, for reviewers, demo progress), pinned to the bottom.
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
}: {
  page: Page
  onNavigate: (page: Page) => void
}) {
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
      {mobile && <span>{collapsed ? 'Menu' : 'Close'}</span>}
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
          <ul className="space-y-1">
            {PAGES.map((p) => (
              <li key={p.id}>
                <button
                  type="button"
                  onClick={() => openFromSidebar(() => onNavigate(p.id))}
                  aria-current={page === p.id ? 'page' : undefined}
                  className={cn(
                    'sidebar-link flex h-10 w-full items-center gap-3 rounded-lg px-4 text-left text-[14px] transition-colors',
                    page === p.id
                      ? 'bg-brand-soft font-semibold text-brand'
                      : 'text-ink hover:bg-row hover:text-ink-strong',
                  )}
                >
                  <span className="flex size-6 shrink-0 items-center justify-center">
                    {p.id === 'coaching' ? (
                      <CoachMark className={cn('size-6', page !== p.id && 'grayscale')} />
                    ) : (
                      <p.icon className="size-[18px] shrink-0" strokeWidth={1.75} />
                    )}
                  </span>
                  <span className="sidebar-label">{p.label}</span>
                </button>
              </li>
            ))}
          </ul>
        </nav>

      </div>
      <FooterRow collapsed={collapsed} />
    </aside>
  )
}
