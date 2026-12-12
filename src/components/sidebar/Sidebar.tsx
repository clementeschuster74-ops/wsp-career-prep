import { CoachMark } from '@/components/shared/CoachMark'
import {
  BookOpen,
  Clock,
  Ellipsis,
  MessageSquareText,
  Pin,
  PinOff,
  Search,
  SquarePen,
  Target,
  UsersRound,
  type LucideIcon,
} from 'lucide-react'
import { useEffect, useId, useLayoutEffect, useRef, useState } from 'react'
import wspLogo from '@/assets/wsp-logo.svg'
import wspLogoDark from '@/assets/wsp-logo-dark.svg'
import { PAGES, TOP_BAR_END, type Page } from '@/data/nav'
import { cn, relativeDay } from '@/lib/utils'
import { useCoachChats } from '@/data/coachChats'
import { exit, useIndicator } from '@/lib/motion'
import { mockHistory, studyHistory } from '@/data/historySearch'
import { useProgress } from '@/data/progress'
import { openCoach, pinCoachChat } from '@/lib/coachBridge'
import { goTo } from '@/lib/coachMode'
import { useLocation } from '@/lib/router'
import { DemoMenu, showDemo } from './DemoMenu'
import { ProfileMenu } from './ProfileMenu'
import { PAGE_PATH } from '@/lib/routes'
import { useRole } from '@/lib/role'
import { clearComposerDraft, COACH_START_DRAFT } from '@/lib/composerDraft'

// The search shortcut (App.tsx takes ⌘K or Ctrl+K), labelled for this platform.
const SEARCH_KEYS = /Mac|iP(hone|ad|od)/.test(navigator.platform) ? '⌘K' : 'Ctrl K'

type Row = {
  id: string
  title: string
  at: number
  active?: boolean
  open: () => void
  // A Coach chat's pin: whether it's pinned, and the action that flips it.
  pinned?: boolean
  pin?: () => void
}
type Group = { label: string; icon: LucideIcon; rows: Row[] }
type Panel = 'pinned' | 'history'

// One item in a chat panel: its type icon, title and when it last moved, marked when it's open.
function HistoryRow({
  icon: Icon,
  row,
  onChoose,
}: {
  icon: LucideIcon
  row: Row
  onChoose: () => void
}) {
  return (
    <li>
      <button
        type="button"
        aria-current={row.active || undefined}
        onClick={onChoose}
        className={cn(
          'flex min-h-11 w-full items-center gap-2.5 rounded-md px-2.5 py-2 text-left text-[14px] transition-colors hover:bg-row',
          row.active ? 'bg-row font-medium text-ink-strong' : 'text-ink hover:text-ink-strong',
        )}
      >
        <Icon className="size-4 shrink-0 text-icon-muted" strokeWidth={1.75} aria-hidden="true" />
        {/* A long title wraps rather than being cut off */}
        <span className="min-w-0 flex-1 break-words">{row.title}</span>
        <span className="shrink-0 text-[13px] text-muted">{relativeDay(row.at)}</span>
      </button>
    </li>
  )
}

// One chat control, a row like the nav links (an icon square in the rail).
function ChatControl({
  icon: Icon,
  label,
  children,
  ...props
}: { icon: LucideIcon; label: string } & React.ComponentProps<'button'>) {
  return (
    <button
      type="button"
      className="sidebar-link flex h-11 w-full items-center gap-3 rounded-lg px-4 text-left text-[15px] text-ink transition-colors hover:bg-row hover:text-ink-strong"
      {...props}
    >
      <span className="flex size-6 shrink-0 items-center justify-center">
        <Icon className="size-5 shrink-0" strokeWidth={1.75} aria-hidden="true" />
      </span>
      <span className="sidebar-label">{label}</span>
      {children}
    </button>
  )
}

// Pinned or History: a flyout beside the sidebar. A native modal dialog, so focus
// moves in and only one is open at a time; Escape and an outside click close it.
function ChatPanel({
  panel,
  groups,
  dialog,
  onClose,
}: {
  panel: Panel | null
  groups: Group[]
  dialog: React.RefObject<HTMLDialogElement | null>
  onClose: () => void
}) {
  const titleId = useId()
  // It fades out first; data-closing is cleared with the close, so the next opening starts clean.
  const close = () =>
    exit(dialog.current, () => {
      dialog.current?.removeAttribute('data-closing')
      dialog.current?.close()
      onClose()
    })
  const shown = groups.filter((g) => g.rows.length)
  return (
    <dialog
      ref={dialog}
      aria-labelledby={titleId}
      className="chat-flyout enter-pop"
      onClick={(event) => event.target === dialog.current && close()}
      onCancel={(event) => {
        event.preventDefault()
        close()
      }}
    >
      <div className="p-1.5">
        <h2
          id={titleId}
          className="flex min-h-9 items-center px-2.5 text-[15px] font-semibold text-ink-strong"
        >
          {panel === 'pinned' ? 'Pinned' : 'History'}
        </h2>
        {shown.length === 0 && (
          <p className="px-2.5 pt-1 pb-2 text-[13px] leading-relaxed text-card-body">
            {panel === 'pinned'
              ? 'No pinned chats yet.'
              : 'No study sessions, mock interviews or chats yet.'}
          </p>
        )}
        {shown.map((g) => (
          <section key={g.label} aria-label={g.label} className="mt-1">
            {/* A lone group needs no label: the panel's title says what it holds. */}
            {groups.length > 1 && (
              <h3 className="flex h-8 items-center px-2.5 text-[13px] font-medium text-muted">
                {g.label}
                <span className="ml-auto text-muted-faint">{g.rows.length}</span>
              </h3>
            )}
            <ul>
              {g.rows.map((row) => (
                <HistoryRow
                  key={row.id}
                  icon={g.icon}
                  row={row}
                  onChoose={() => {
                    close()
                    row.open()
                  }}
                />
              ))}
            </ul>
          </section>
        ))}
      </div>
    </dialog>
  )
}

// One chat, study session or mock in the expanded sidebar: its title, left-aligned. A chat also
// has a "…" menu (on hover or focus, always on touch screens) to pin or unpin it, and a pin mark
// while pinned. The menu is fixed under its button, so a list that scrolls inside can't clip it;
// it always opens downward (src/lib/dropDown.ts), and near the screen's foot it keeps the room
// there is and scrolls inside. Any scroll or resize, which moves the button, closes it.
function ListRow({ row }: { row: Row }) {
  const [menu, setMenu] = useState<React.CSSProperties | null>(null)
  const root = useRef<HTMLLIElement>(null)
  const more = useRef<HTMLButtonElement>(null)
  const place = (): React.CSSProperties => {
    const r = more.current!.getBoundingClientRect()
    const { clientWidth: w, clientHeight: h } = document.documentElement
    return {
      right: w - r.right,
      top: r.bottom - 4,
      maxHeight: Math.max(44, h - r.bottom - 4),
      overflowY: 'auto',
    }
  }
  useEffect(() => {
    if (!menu) return
    root.current?.querySelector<HTMLElement>('[role=menuitem]')?.focus({ preventScroll: true })
    const outside = (e: PointerEvent) => {
      if (!root.current?.contains(e.target as Node)) setMenu(null)
    }
    const moved = () => {
      if (root.current?.contains(document.activeElement))
        more.current?.focus({ preventScroll: true })
      setMenu(null)
    }
    document.addEventListener('pointerdown', outside)
    document.addEventListener('scroll', moved, true)
    window.addEventListener('resize', moved)
    return () => {
      document.removeEventListener('pointerdown', outside)
      document.removeEventListener('scroll', moved, true)
      window.removeEventListener('resize', moved)
    }
  }, [menu])
  return (
    <li
      ref={root}
      data-row={row.id}
      className="group/row relative"
      onKeyDown={(e) => {
        if (e.key !== 'Escape' || !menu) return
        // Closes the menu only, not the phone menu around it.
        e.stopPropagation()
        setMenu(null)
        more.current?.focus()
      }}
    >
      <button
        type="button"
        aria-current={row.active || undefined}
        onClick={row.open}
        className={cn(
          'sidebar-row flex min-h-11 w-full items-center rounded-lg px-4 py-2 text-left text-[14px] transition-colors hover:bg-row hover:text-ink-strong',
          row.pin && 'pr-11',
          row.active ? 'bg-row font-medium text-ink-strong' : 'text-ink',
        )}
      >
        {/* A long title wraps; the fit above counts each row's own height */}
        <span className="min-w-0 break-words">{row.title}</span>
      </button>
      {row.pin && (
        <>
          {row.pinned && (
            <Pin
              className="pointer-events-none absolute top-1/2 right-3.5 size-3.5 -translate-y-1/2 text-icon-muted transition-opacity group-focus-within/row:opacity-0 group-hover/row:opacity-0 [@media(hover:none)]:hidden"
              strokeWidth={1.75}
              aria-hidden="true"
            />
          )}
          <button
            ref={more}
            type="button"
            aria-label={`More for ${row.title}`}
            aria-haspopup="menu"
            aria-expanded={!!menu}
            onClick={() => setMenu((m) => (m ? null : place()))}
            className="absolute top-0 right-0 flex size-11 items-center justify-center rounded-lg text-muted opacity-0 transition-opacity group-focus-within/row:opacity-100 group-hover/row:opacity-100 hover:text-ink-strong aria-expanded:opacity-100 [@media(hover:none)]:opacity-100"
          >
            <Ellipsis className="size-4" strokeWidth={2} aria-hidden="true" />
          </button>
          {menu && (
            <div
              role="menu"
              aria-label={row.title}
              style={menu}
              className="wsp-popover fixed z-40 w-44 rounded-xl border border-card-border bg-surface p-1.5 shadow-lg"
            >
              <button
                type="button"
                role="menuitem"
                onClick={() => {
                  setMenu(null)
                  more.current?.focus()
                  row.pin!()
                }}
                className="flex min-h-11 w-full items-center gap-2.5 rounded-md px-2.5 text-left text-[14px] text-ink hover:bg-row hover:text-ink-strong"
              >
                {row.pinned ? (
                  <PinOff
                    className="size-4 text-icon-muted"
                    strokeWidth={1.75}
                    aria-hidden="true"
                  />
                ) : (
                  <Pin className="size-4 text-icon-muted" strokeWidth={1.75} aria-hidden="true" />
                )}
                {row.pinned ? 'Unpin' : 'Pin'}
              </button>
            </div>
          )}
        </>
      )}
    </li>
  )
}

// A list of rows (Pinned, History) in the expanded sidebar, under its title: on a wide screen the
// Pinned or History control, which opens the whole list; in the phone menu a label. Neither is a
// heading, so the sidebar's lists never come before the page's h1 in the heading outline.
function RowSection({
  label,
  rows,
  control,
}: {
  label: string
  rows: Row[]
  control?: React.ReactNode
}) {
  const id = useId()
  return (
    <section
      aria-labelledby={control ? undefined : id}
      aria-label={control ? label : undefined}
      className={control ? 'mt-1.5' : 'mt-4'}
    >
      {control ?? (
        <p id={id} className="px-4 pb-1 text-[13px] font-medium text-muted">
          {label}
        </p>
      )}
      {rows.length > 0 && (
        <ul>
          {rows.map((row) => (
            <ListRow key={row.id} row={row} />
          ))}
        </ul>
      )}
    </section>
  )
}

// The drill sets the student has worked in (data/drillOrder), worked out once the question data
// loads, so the sidebar doesn't carry it on the first screen.
type DrillItem = { id: string; title: string; at: number; to: string }
function useDrillHistory(drills: ReturnType<typeof useProgress>['drills']) {
  const role = useRole()
  const [items, setItems] = useState<DrillItem[]>([])
  useEffect(() => {
    let live = true
    void import('@/data/drillOrder').then((m) => live && setItems(m.drillHistory(role, drills)))
    return () => {
      live = false
    }
  }, [role, drills])
  return items
}

// The student's profile (with the theme inside it) and, for reviewers, demo progress, pinned below
// the sidebar.
function FooterRow({ collapsed }: { collapsed: boolean }) {
  return (
    <div className="sidebar-footer" aria-hidden={collapsed} inert={collapsed}>
      <ProfileMenu />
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
  // Live: the panels re-render as progress (or the Coach's chats) change.
  const progress = useProgress()
  const chats = useCoachChats()
  const { path } = useLocation()
  const [panel, setPanel] = useState<Panel | null>(null)
  const dialog = useRef<HTMLDialogElement>(null)
  const trigger = useRef<HTMLButtonElement | null>(null)
  // A chat just pinned or unpinned: it moves between Pinned and History, so its "…" button is
  // remounted, and keyboard focus follows it there. It stays listed (`kept`) even when older than
  // the rows a list shows, until the menu closes or the page changes.
  const refocus = useRef<string | null>(null)
  const [kept, setKept] = useState<{ id: string; view: string } | null>(null)
  const searchRef = useRef<HTMLButtonElement>(null)
  const [mobile, setMobile] = useState(
    () => window.matchMedia?.('(max-width: 900px)').matches ?? false,
  )
  const [collapsed, setCollapsed] = useState(mobile)
  const [resizing, setResizing] = useState(false)
  // Cleared as the view changes (React's state-from-render pattern), so it never comes back.
  const view = `${page} ${collapsed}`
  if (kept && kept.view !== view) setKept(null)
  const keptId = kept?.view === view ? kept.id : null
  const sidebarRef = useRef<HTMLElement>(null)
  const toggleRef = useRef<HTMLButtonElement>(null)
  useEffect(() => {
    const media = window.matchMedia?.('(max-width: 900px)')
    const changed = () => {
      setMobile(media?.matches ?? false)
      setResizing(false)
      // Phones start closed; back on a wide screen the sidebar opens again.
      setCollapsed(media?.matches ?? false)
      // The flyouts belong to wide screens.
      dialog.current?.close()
      setPanel(null)
    }
    media?.addEventListener?.('change', changed)
    return () => media?.removeEventListener?.('change', changed)
  }, [])
  // The lift of `inert` still to come, once the menu has closed over the page it opened on.
  const lift = useRef(0)
  // A layout effect: picking a page closes the menu in the same update that draws the page, and
  // its cleanup must lift `inert` before that page is first styled. Lifted after (a plain effect),
  // every element of the new page was styled a second time, 160 ms on a slow phone.
  useLayoutEffect(() => {
    if (!mobile || collapsed) return
    const main = document.querySelector<HTMLElement>('main.app-workspace')
    const openedOn = location.href
    // Opened again before that lift: the page stays set aside.
    cancelAnimationFrame(lift.current)
    // Once the menu has opened over the page (180 ms, index.css), not in the tap that opens it:
    // `inert` restyles every element of the page, 80 ms for a long list on a slow phone, before
    // the menu could show. Until then the menu covers the page and holds Tab, as after.
    const aside = setTimeout(() => main && (main.inert = true), 250)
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
      clearTimeout(aside)
      const free = () => main && (main.inert = false)
      // Closed over the page it opened on (the toggle, Escape, Search): lifting restyles every
      // element of that page, 100 ms for a long list on a slow phone, so it waits for the frame
      // that starts the close. A tap that lands meanwhile is handled after it.
      if (location.href === openedOn)
        lift.current = requestAnimationFrame(() => (lift.current = requestAnimationFrame(free)))
      else free()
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
  // The chat controls (Search, Pinned, History) show on every page; only the phone's closed-bar
  // New conversation is the AI Coach's.
  const coach = page === 'coaching'
  // A fresh start: what was typed on the AI Coach start screen goes too.
  const newConversation = () => {
    clearComposerDraft(COACH_START_DRAFT)
    onNewConversation()
  }
  const chatRows = (pinned: boolean): Row[] =>
    chats
      .filter((c) => c.pinned === pinned)
      .map((c) => ({
        ...c,
        id: `chat ${c.id}`,
        open: () => openFromSidebar(() => openCoach({ kind: 'thread', id: c.id })),
        pin: () => {
          refocus.current = `chat ${c.id}`
          setKept({ id: `chat ${c.id}`, view })
          pinCoachChat(c.id, !c.pinned)
        },
      }))
  const study: Row[] = studyHistory(progress).map((s) => ({
    ...s,
    active: path === `${PAGE_PATH.coaching}/${s.id}`,
    open: () => openFromSidebar(() => onOpen(s.id)),
  }))
  const mocks: Row[] = mockHistory(progress).map((m) => {
    const to = `${PAGE_PATH['mock-interviews']}/${m.id}`
    return { ...m, active: path === to, open: () => openFromSidebar(() => goTo(to)) }
  })
  const drills: Row[] = useDrillHistory(progress.drills).map((d) => ({
    ...d,
    open: () => openFromSidebar(() => goTo(d.to)),
  }))
  const pinned = chatRows(true)
  const recent = chatRows(false)
  const groups: Group[] =
    panel === 'pinned'
      ? [{ label: 'Chats', icon: MessageSquareText, rows: pinned }]
      : [
          { label: 'Drills', icon: Target, rows: drills },
          { label: 'Study sessions', icon: BookOpen, rows: study },
          { label: 'Mock interviews', icon: UsersRound, rows: mocks },
          { label: 'Chats', icon: MessageSquareText, rows: recent },
        ]
  // The expanded sidebar's History: everything unpinned, newest first; its flyout and Search find
  // the rest. The phone menu keeps a short history (three of each) so its links keep their room.
  // On a wide screen the sidebar stays put: Pinned, then History, list only as many rows as fit
  // (`room`), so it scrolls only when even its links don't fit (a short window, 200% zoom).
  const bodyRef = useRef<HTMLDivElement>(null)
  const [room, setRoom] = useState(Infinity)
  const short = (rows: Row[], n: number) => rows.filter((r, i) => i < n || r.id === keptId)
  const pinnedShown = short(pinned, mobile ? 3 : room)
  const recents = short(
    [...recent, ...drills, ...study, ...mocks].sort((a, b) => b.at - a.at),
    mobile ? 3 : Math.min(8, Math.max(0, room - pinnedShown.length)),
  )
  const shown = pinnedShown.length + recents.length
  // The body's height and rows when some were last taken away: rows differ in height (a long title
  // wraps), so adding one back to the same body and rows could overflow again and loop forever
  const shrunkAt = useRef('')
  const everyRow = [...pinned, ...recent, ...drills, ...study, ...mocks].map((r) => r.id).join()
  useLayoutEffect(() => {
    const body = bodyRef.current
    if (!body || mobile || !body.clientHeight) return
    const fit = () => {
      const rows = [...body.querySelectorAll<HTMLElement>('[data-row]')]
      const last = body.lastElementChild as HTMLElement | null
      const used = last ? last.offsetTop - body.offsetTop + last.offsetHeight + 16 : 0
      const at = `${body.clientHeight} ${everyRow}`
      let spare = body.clientHeight - used
      if (spare < 0 && shown > 0) {
        // Off the end, by each row's own height, until the rest fit
        let n = shown
        while (n > 0 && spare < 0) spare += rows[--n]?.offsetHeight ?? 36
        shrunkAt.current = at
        setRoom(n)
      } else if (at !== shrunkAt.current) {
        const height = Math.max(36, ...rows.map((r) => r.offsetHeight))
        if (spare >= height) setRoom((n) => (n > shown ? n : shown + Math.floor(spare / height)))
      }
    }
    fit()
    const observer = new ResizeObserver(fit)
    observer.observe(body)
    return () => observer.disconnect()
  })
  useLayoutEffect(() => {
    const id = refocus.current
    refocus.current = null
    const root = sidebarRef.current
    if (!id || !root || root.contains(document.activeElement)) return
    const row = [...root.querySelectorAll<HTMLElement>('[data-row]')].find(
      (r) => r.dataset.row === id,
    )
    // Gone from both lists (the Coach deleted it): focus stays in the sidebar, on Search.
    ;(row?.querySelector<HTMLElement>('[aria-haspopup=menu]') ?? searchRef.current)?.focus()
  }, [chats])
  const openPanel = (next: Panel) => (event: React.MouseEvent<HTMLButtonElement>) => {
    trigger.current = event.currentTarget
    setPanel(next)
  }
  // Opened once its content is in, so the flyout can sit beside its trigger, inside the viewport.
  useLayoutEffect(() => {
    const d = dialog.current
    if (!panel || !d) return
    if (!d.open) d.showModal()
    const rail = sidebarRef.current?.getBoundingClientRect().right ?? 0
    const top = trigger.current?.getBoundingClientRect().top ?? 8
    d.style.left = `${rail + 8}px`
    d.style.top = `${Math.max(8, Math.min(top - 8, innerHeight - d.offsetHeight - 8))}px`
  }, [panel])
  const closePanel = () => {
    setPanel(null)
    trigger.current?.focus()
  }
  const flyout = (p: Panel) => (
    <ChatControl
      icon={p === 'pinned' ? Pin : Clock}
      label={p === 'pinned' ? 'Pinned' : 'History'}
      aria-haspopup="dialog"
      aria-expanded={panel === p}
      onClick={openPanel(p)}
    />
  )
  const navigationId = useId()
  const rail = collapsed && !mobile
  // The current page's highlight slides between nav items (the shared indicator, lib/motion), and
  // to the rail's square as it collapses (the list keeps its width, so nothing else resizes).
  const navList = useIndicator<HTMLUListElement>(`${page} ${rail}`, "[aria-current='page']")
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
      className="sidebar-toggle flex size-7 shrink-0 items-center justify-center rounded-lg text-muted transition-colors hover:bg-tab hover:text-ink"
    >
      {/* Lucide's Menu, drawn here so its bars can turn a quarter (index.css) */}
      <svg
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        strokeWidth={1.75}
        strokeLinecap="round"
        className="size-6"
        aria-hidden="true"
      >
        <path d="M4 5h16" />
        <path d="M4 12h16" />
        <path d="M4 19h16" />
      </svg>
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
        <button
          type="button"
          className="sidebar-logo flex items-center rounded-md"
          aria-label="Wall Street Prep, go to Home"
          aria-hidden={rail}
          inert={rail}
          onClick={() => openFromSidebar(() => onNavigate('report-card'))}
        >
          <img src={wspLogo} alt="" className="h-[18px] w-auto dark:hidden" />
          <img src={wspLogoDark} alt="" className="hidden h-[18px] w-auto dark:block" />
        </button>
        {/* Phones, on the AI Coach: a new chat in the closed bar. */}
        {mobile && collapsed && coach && (
          <button
            type="button"
            aria-label="New conversation"
            onClick={newConversation}
            className="sidebar-brand-action"
          >
            <SquarePen className="size-5" strokeWidth={1.75} aria-hidden="true" />
          </button>
        )}
        {/* Phones: the page's own control in the closed bar (Home's practice streak). */}
        <div id={TOP_BAR_END} className="sidebar-brand-end" />
      </div>

      {/* Collapsed on a wide screen, the nav stays as an icon rail; on a phone it closes. */}
      <div
        ref={bodyRef}
        id={navigationId}
        className="sidebar-body"
        style={{ '--menu-links': PAGES.length } as React.CSSProperties}
      >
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

        {/* The chats, on every page, under the links: New conversation, Search (⌘K), Pinned and
            History (both open a flyout of the whole list), the same four in the rail (as icons
            named by tooltip) and expanded, where Pinned and History each list their latest under
            them, like a chat app's sidebar. The phone menu has Search and the two short lists,
            without New conversation (its top bar has one on the AI Coach). */}
        <div
          role="group"
          aria-label="Chats"
          className="sidebar-chats enter-fade mt-6 border-t border-sidebar-border pt-5"
          aria-hidden={mobile && collapsed}
          inert={mobile && collapsed}
        >
          <div className="space-y-1.5">
            {!mobile && (
              <ChatControl
                icon={SquarePen}
                label="New conversation"
                onClick={() => openFromSidebar(newConversation)}
              />
            )}
            <ChatControl
              ref={searchRef}
              icon={Search}
              label="Search"
              aria-keyshortcuts="Meta+K"
              onClick={() => openFromSidebar(onSearch)}
            >
              {!rail && !mobile && (
                <kbd aria-hidden="true" className="ml-auto font-sans text-[13px] text-muted">
                  {SEARCH_KEYS}
                </kbd>
              )}
            </ChatControl>
            {rail && flyout('pinned')}
            {rail && flyout('history')}
          </div>
          {!rail && (
            <>
              {(!mobile || pinnedShown.length > 0) && (
                <RowSection
                  label="Pinned"
                  rows={pinnedShown}
                  control={mobile ? undefined : flyout('pinned')}
                />
              )}
              {(!mobile || recents.length > 0) && (
                <RowSection
                  label="History"
                  rows={recents}
                  control={mobile ? undefined : flyout('history')}
                />
              )}
            </>
          )}
        </div>
      </div>
      {!mobile && <ChatPanel panel={panel} groups={groups} dialog={dialog} onClose={closePanel} />}
      <FooterRow collapsed={collapsed} />
    </aside>
  )
}
