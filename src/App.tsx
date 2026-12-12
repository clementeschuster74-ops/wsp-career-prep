import { Suspense, useEffect, useLayoutEffect, useRef, useState } from 'react'
import { preload } from 'react-dom'
import heroArt from '@/assets/home/hero-character.webp'
import { ChapterTabs } from '@/components/home/ChapterTabs'
import { CurriculumSections, SessionSearchResults } from '@/components/home/CurriculumSections'
import { SESSION_STATUSES } from '@/data/sessionStatus'
import { FilterMenu } from '@/components/questions/FilterControls'
import { StatusIcon } from '@/components/home/CurriculumSections'
import type { LessonStatus } from '@/data/curriculum'
import { PlaceholderPage } from '@/components/home/PlaceholderPage'
import { PlacementTest } from '@/components/report/PlacementTestPage'
import { CoachWorkspace } from '@/components/coach/CoachWorkspace'
import { Breadcrumb } from '@/components/shared/Breadcrumb'
import { secondaryButton } from '@/components/shared/buttons'
import { RolePicker } from '@/components/shared/RolePicker'
import { StartSessionButton } from '@/components/home/StartSessionButton'
import { SaveNotice } from '@/components/shared/SaveNotice'
import { ResumeBuilder } from '@/components/resume/ResumeBuilder'
import { useWarmModules, warmModules } from '@/lib/warmModules'
import { ListSearch } from '@/components/shared/ListSearch'
import { SearchDialog } from '@/components/search/SearchDialog'
import { Sidebar } from '@/components/sidebar/Sidebar'
import { BadgeWatcher } from '@/components/home/BadgeWatcher'
import { CHAPTERS, CURRICULA, type Chapter } from '@/data/curriculum'
import { isAIPage, PAGES } from '@/data/nav'
import { findSession } from '@/data/built'
import type { SessionRef } from '@/data/sessions'
import { goToPage, rememberPlace } from '@/lib/lastPlace'
import { goTo } from '@/lib/coachMode'
import { openCoach } from '@/lib/coachBridge'
import { fileMode } from '@/lib/currentUrl'
import { landing, LANDING } from '@/lib/landing'
import { keepOffline } from '@/lib/offline'
import { loadLessonIcons } from '@/lib/lessonIcons'
import { lazyPage } from '@/lib/lazyPage'
import { play } from '@/lib/motion'
import { startView } from '@/lib/analytics'
import { currentUrl, navigate, useLocation } from '@/lib/router'
import { movedHome, PAGE_PATH, pageOf, subpath, topicFromSlug, topicSlug } from '@/lib/routes'
import { cn } from '@/lib/utils'
import { welcomeDue } from '@/lib/welcomeDue'

// Each of these pages is a file of its own (lib/lazyPage): they read the ~2,000 questions, which
// load apart from the app's frame.
const QuestionBank = lazyPage(() =>
  import('@/components/questions/QuestionBank').then((m) => m.QuestionBank),
)
const MockInterviews = lazyPage(() =>
  import('@/components/mock/MockInterviews').then((m) => m.MockInterviews),
)
// Mock interview's catalog, and the study library's overview, read the same data.
const MockHome = lazyPage(() => import('@/components/mock/MockHome').then((m) => m.MockHome))
const CommandCenter = lazyPage(() =>
  import('@/components/owner/CommandCenter').then((m) => m.CommandCenter),
)
const SessionsOverview = lazyPage(() =>
  import('@/components/coach/SessionLists').then((m) => m.SessionsOverview),
)
// A study session and the Applications tracker are files of their own too: neither is on the
// first screen, and a session brings its syllabus' goal text with it.
const SessionView = lazyPage(() =>
  import('@/components/session/SessionView').then((m) => m.SessionView),
)
const Applications = lazyPage(() =>
  import('@/components/applications/Applications').then((m) => m.Applications),
)
const Home = lazyPage(() => import('@/components/home/Home').then((m) => m.Home))
// The Coach's start page brings the composer and voice with it, which no other part of the frame
// needs.
// Study's "Build your own session" and the sessions built with it: a file of their own, fetched
// with the study library.
const BuildSessionDialog = lazyPage(() =>
  import('@/components/home/BuildSession').then((m) => m.BuildSessionDialog),
)
const BuiltSessions = lazyPage(() =>
  import('@/components/home/BuildSession').then((m) => m.BuiltSessions),
)
const CoachStart = lazyPage(() => import('@/components/coach/CoachStart').then((m) => m.CoachStart))
// Once the first screen is up, fetch the other big pages in the background so they open at once:
// after the page this visit landed on (its file started with the app's: lib/landing) and the
// question data every page shares, so neither is slowed down.
const prefetch = () =>
  Promise.allSettled([landing(), import('@/data/focus'), import('@/data/questionIndex')])
    .then(() =>
      Promise.allSettled([
        import('@/data/demo'),
        loadLessonIcons(),
        ...[
          Home,
          QuestionBank,
          MockInterviews,
          MockHome,
          SessionsOverview,
          SessionView,
          Applications,
          PlacementTest,
          CoachStart,
        ].map((page) => page.preload()),
      ]),
    )
    // Last, once those are in, the embedded modules (the Coach, Resume Builder) start in the
    // background while Home itself is open: the Coach with the app's voice, which its frame
    // waits for (CoachWorkspace, which asks again if this request failed).
    .then(() => import('@/lib/coachVoice').catch(() => {}))
    .then(() => warmModules(() => ['/', PAGE_PATH['report-card']].includes(currentUrl().pathname)))
    // And with all of that in the browser's cache, the service worker keeps it for the next visit.
    .finally(keepOffline)
// It starts a second after the app itself first shows (App, below), in the browser's next idle
// moment once the page's load event has been. Not when this file arrives: behind the log-in that
// put three megabytes on the line of a visitor who had not logged in yet, and their work on the
// phone under the student's typing; behind the log-in only the app and Home load (main.tsx). And
// not as the app mounts: asking for some forty files then is work in the middle of the first
// screen's own render (after a quick log-in, Home showed 50 ms later on a mid-range phone).
const prefetchSoon = () => {
  const whenIdle = () => (window.requestIdleCallback ?? setTimeout)(prefetch)
  const timer = setTimeout(() => {
    // The load event has usually been by now, and never comes again.
    if (document.readyState === 'complete') whenIdle()
    else window.addEventListener('load', whenIdle, { once: true })
  }, 1000)
  return () => clearTimeout(timer)
}
// The landing page's file is usually here before this one (lib/landing): at hand, it shows with
// the frame in one step (lib/lazyPage). A failed request is the page's own to report.
// The study library has no page file, only its lesson icons; the Coach's voice is its frame's to
// ask for.
if (LANDING === 'library') void loadLessonIcons()
else if (LANDING && LANDING !== 'ask')
  void {
    bank: QuestionBank,
    home: Home,
    applications: Applications,
    session: SessionView,
    coach: CoachStart,
  }[LANDING].preload().catch(() => {})
if (typeof window !== 'undefined') {
  // Home's largest paint is its next step's picture, which was asked for when its card was drawn:
  // a third of a second of a phone's work after the last of the app's files arrived, the line
  // idle, and so painted after everything else. Asked for as this file runs, it is in Home's
  // first paint. Only where Home's first screen shows next (behind the log-in a browser warns
  // that it went unused), and not in the one-file build, where the picture is part of the page.
  const { pathname } = currentUrl()
  if (
    !fileMode() &&
    !welcomeDue() &&
    pageOf(pathname) === 'report-card' &&
    !subpath(pathname, 'report-card')
  )
    preload(heroArt, { as: 'image', fetchPriority: 'high' })
}

// Study's "Build your own session" button opens BuildSessionDialog, where the AI writes a session
// for a typed topic (docs/ai-session-builder.md). The panel it once opened (BuildSessionPanel), the
// role picker's topic priority line
// (RolePriority) and the How coaching works popover (HowCoachingWorks) are not shown on any page.

// How many study sessions a topic has
const sessionCount = (c: Chapter) => CURRICULA[c].reduce((n, sec) => n + sec.lessons.length, 0)

export default function App() {
  useEffect(prefetchSoon, [])
  // The URL decides the page, the Study Sessions topic tab, and any open session (see lib/routes).
  const { path, params } = useLocation()
  const page = pageOf(path)
  const resumeActive = page === 'resume-builder' || page === 'networking'
  const askActive = page === 'ask'
  const sidebarPage = isAIPage(page)
    ? 'coaching'
    : page === 'paper-lbo' || page === 'practice-tools'
      ? 'question-bank'
      : page
  // Mock interview's page (a bare /mock-interviews; an old ?source= link opens setup).
  const mockHome = path === PAGE_PATH['mock-interviews'] && !params.get('source')
  useEffect(() => {
    if (page === 'practice-tools') navigate('/questions', { replace: true })
  }, [page])
  // Home's old addresses (/progress, /report-card) move to /home, keeping the rest of the link
  const oldHome = movedHome(`${path}${params.size ? `?${params}` : ''}`)
  useEffect(() => {
    if (oldHome) navigate(oldHome, { replace: true })
  }, [oldHome])
  const [resumeVisited, setResumeVisited] = useState(resumeActive)
  if (resumeActive && !resumeVisited) setResumeVisited(true)
  const [mockVisited, setMockVisited] = useState(page === 'mock-interviews')
  if (page === 'mock-interviews' && !mockVisited) setMockVisited(true)
  const [coachVisited, setCoachVisited] = useState(askActive)
  if (askActive && !coachVisited) setCoachVisited(true)
  // Both also start ahead of their first visit, in the background: the Coach, then the Resume
  // Builder (lib/warmModules).
  const warm = useWarmModules()
  // A request for the Coach from another page (a pin, lib/coachBridge) loads it in the background.
  useEffect(() => {
    const load = () => setCoachVisited(true)
    window.addEventListener('wsp-coach-request', load)
    return () => window.removeEventListener('wsp-coach-request', load)
  }, [])
  const topic = topicFromSlug(params.get('topic'))
  // The study library's topic, or every topic (All, where it opens, like Questions)
  const chapter: Chapter | null = topic && topic !== 'all' ? topic : null
  const lessonId = page === 'coaching' ? subpath(path, 'coaching') : null
  const session: SessionRef | null =
    lessonId && findSession(lessonId) ? { kind: 'lesson', lessonId } : null
  // The search, Study's or the library's, kept in the URL like the Question Bank's.
  const query = page === 'coaching' ? (params.get('q') ?? '') : ''
  // `sessionKey` remounts the chat each time a session is opened, so reopening starts it fresh.
  const [sessionKey, setSessionKey] = useState(0)
  // `from` is a question just drilled, so the session can open on what that drill missed.
  const openLesson = (id: string, from?: string) => {
    navigate(`${PAGE_PATH.coaching}/${id}${from ? `?from=${encodeURIComponent(from)}` : ''}`)
    setSessionKey((k) => k + 1)
    window.scrollTo(0, 0)
  }
  // Undefined on a page outside the sidebar (Path, the owner's Command Center)
  const current = PAGES.find((p) => p.id === sidebarPage)
  // /sessions is the study library: what's in progress, For you and finished, then every session a
  // topic at a time, with a Status filter. An older link's show=in-progress (etc.) is that status.
  const statusFilter: LessonStatus | null =
    SESSION_STATUSES.find((f) => f.id === (params.get('status') ?? params.get('show')))?.id ?? null
  const libraryUrl = (topic: Chapter | null, status: LessonStatus | null, q = '') =>
    `${PAGE_PATH.coaching}?topic=${topicSlug(topic ?? 'all')}${q ? `&q=${encodeURIComponent(q)}` : ''}${status ? `&status=${status}` : ''}`
  const setStatus = (status: LessonStatus | null) =>
    navigate(libraryUrl(chapter, status, query), { replace: true })
  // The library's search looks through every topic, the current one first.
  const setQuery = (q: string) => navigate(libraryUrl(chapter, statusFilter, q), { replace: true })
  // Search across the student's history: the sidebar's Search, or ⌘K / Ctrl+K anywhere.
  const [searching, setSearching] = useState(false)
  const [building, setBuilding] = useState(false)
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k') {
        e.preventDefault()
        setSearching((s) => !s)
      }
    }
    document.addEventListener('keydown', onKeyDown)
    return () => document.removeEventListener('keydown', onKeyDown)
  }, [])
  // Another saved conversation of a session (New conversation opens a new one), or one found by search,
  // opened at a message (`m`).
  const openConversation = (id: string, conversation: string, at?: number) => {
    navigate(
      `${PAGE_PATH.coaching}/${id}?c=${encodeURIComponent(conversation)}${at !== undefined ? `&m=${at}` : ''}`,
    )
    setSessionKey((k) => k + 1)
  }
  // The sidebar's New conversation: the AI Coach start on its last tab, fresh (remounted, so an
  // unsent message there is cleared; nothing saved is touched) and ready to type.
  // The start page takes the focus as it mounts: on its first open it shows a moment after the
  // click, or once its file is here (lib/lazyPage).
  const [startKey, setStartKey] = useState(0)
  const focusStart = useRef(false)
  const newConversation = () => {
    goTo(PAGE_PATH.coach)
    setStartKey((k) => k + 1)
    focusStart.current = true
  }
  const [focusDue] = useState(() => () => {
    const due = focusStart.current
    focusStart.current = false
    return due
  })
  // Remember where the student is in each section, for coming back to it from the sidebar.
  const search = params.toString()
  useEffect(() => rememberPlace(path, search), [path, search])
  // Active time on each page and question, for the owner's usage counts (lib/analytics).
  useEffect(
    () =>
      startView(page, page === 'question-bank' ? subpath(path, page)?.toUpperCase() : undefined),
    [page, path],
  )
  // A new page (or study session) fades the workspace in once; a filter, search, tab or step
  // within a page (Questions' Paper LBO tab too) keeps it as it is.
  const main = useRef<HTMLElement>(null)
  const shown = useRef('')
  const view = `${page === 'paper-lbo' ? 'question-bank' : page} ${lessonId ?? ''}`
  useLayoutEffect(() => {
    if (shown.current && shown.current !== view)
      play(main.current, [{ opacity: 0 }, { opacity: 1 }])
    shown.current = view
  }, [view])
  // Each sidebar page names the tab; Home (and a page outside the sidebar) is the app's own name.
  const title =
    current && sidebarPage !== 'report-card'
      ? `${current.label} · Wall Street Prep Interview Prep`
      : 'Wall Street Prep Interview Prep'
  useEffect(() => {
    document.title = title
  }, [title])
  // A move to another sidebar page is read out by name, as a page load would be. Focus stays put:
  // pages take focus themselves when nothing has it (document.body), which moving it would stop.
  const announcer = useRef<HTMLParagraphElement>(null)
  const announcedPage = useRef(sidebarPage)
  useEffect(() => {
    if (announcedPage.current === sidebarPage) return
    announcedPage.current = sidebarPage
    if (announcer.current) announcer.current.textContent = current?.label ?? ''
  }, [sidebarPage, current])
  // "Skip to content" focuses <main>, which is focusable only until focus leaves it: a <main> that
  // stayed focusable would take focus on every click inside it.
  const skip = () => {
    const el = main.current
    if (!el) return
    el.tabIndex = -1
    el.addEventListener('blur', () => el.removeAttribute('tabindex'), { once: true })
    el.focus()
  }

  return (
    <div className="app-shell flex min-h-screen">
      {/* Focuses the workspace rather than linking to #main: the single-file build routes by hash */}
      <button
        type="button"
        onClick={skip}
        className={cn(
          secondaryButton,
          // not-sr-only clears padding; the pill's comes back on focus
          'sr-only focus:not-sr-only focus:fixed focus:top-3 focus:left-3 focus:z-50 focus:px-3.5',
        )}
      >
        Skip to content
      </button>
      <Sidebar
        page={sidebarPage}
        // AI Coach always opens on its start screen; the other pages pick up where you were.
        onNavigate={(p) => (p === 'coaching' ? goTo(PAGE_PATH.coach) : goToPage(p, sidebarPage))}
        onOpen={openLesson}
        onSearch={() => setSearching(true)}
        onNewConversation={newConversation}
      />
      <BadgeWatcher />
      <SaveNotice />
      <p ref={announcer} aria-live="polite" className="sr-only" />
      {building && <BuildSessionDialog onClose={() => setBuilding(false)} onOpen={openLesson} />}
      {searching && (
        <SearchDialog
          onClose={() => setSearching(false)}
          onOpenSession={(id) => {
            setSearching(false)
            openLesson(id)
          }}
          onOpenConversation={(id, conversation, at) => {
            setSearching(false)
            openConversation(id, conversation, at)
          }}
          onOpenMock={(id) => {
            setSearching(false)
            navigate(`${PAGE_PATH['mock-interviews']}/${id}`)
          }}
          onOpenChat={(id) => {
            setSearching(false)
            openCoach({ kind: 'thread', id })
          }}
        />
      )}
      <main
        ref={main}
        id="main"
        className="app-workspace relative min-w-0 flex-1 px-6 outline-none!"
        data-ask={askActive || undefined}
      >
        {mockVisited && (
          <div
            className="mock-mode"
            hidden={page !== 'mock-interviews'}
            inert={page !== 'mock-interviews'}
          >
            <Suspense fallback={null}>
              <MockInterviews active={page === 'mock-interviews'} />
            </Suspense>
          </div>
        )}
        {(resumeVisited || resumeActive || warm > 1) && (
          <ResumeBuilder
            active={resumeActive}
            view={page === 'networking' ? 'networking' : 'resume'}
          />
        )}
        {askActive && (
          <div className="ask-crumb">
            <Breadcrumb mode="ask" />
          </div>
        )}
        {(coachVisited || warm > 0) && <CoachWorkspace active={askActive} />}
        {resumeActive || page === 'practice-tools' || askActive ? null : page === 'coach' ? (
          <CoachStart key={startKey} onOpenLesson={openLesson} focusDue={focusDue} />
        ) : session ? (
          <SessionView
            key={`${lessonId}:${sessionKey}`}
            session={session}
            focus={params.get('focus') ?? undefined}
            from={params.get('from') ?? undefined}
            conversation={params.get('c') ?? undefined}
            at={params.has('m') ? Number(params.get('m')) : undefined}
            // Another conversation (or a new one) reopens the session on it
            onOpenConversation={(id) => openConversation(lessonId!, id)}
          />
        ) : page === 'question-bank' || page === 'paper-lbo' ? (
          <Suspense fallback={null}>
            <QuestionBank onOpenLesson={openLesson} />
          </Suspense>
        ) : page === 'report-card' || page === 'path' ? (
          <Suspense fallback={null}>
            <Home />
          </Suspense>
        ) : page === 'applications' ? (
          <Applications />
        ) : page === 'command-center' ? (
          <Suspense fallback={null}>
            <CommandCenter />
          </Suspense>
        ) : page === 'mock-interviews' ? (
          mockHome && (
            <Suspense fallback={null}>
              <MockHome />
            </Suspense>
          )
        ) : page !== 'coaching' ? (
          <PlaceholderPage
            title={current!.label}
            icon={current!.icon}
            message={page === 'books' ? 'No books loaded' : undefined}
          />
        ) : (
          <div className="study-library mx-auto max-w-[1024px] pb-16">
            <Breadcrumb mode="study">
              <span className="ml-auto max-[600px]:hidden">
                <RolePicker />
              </span>
            </Breadcrumb>
            <h1 className="mt-4">Study sessions</h1>
            {/* The whole library a topic at a time, its controls first, above everything else on
                the page: search and the Status filter on one line, like the Question Bank's toolbar
                (the menu's chips flow as the toolbar's own items, so they wrap below only when a
                filter is on; on phones the menu opens from the toolbar's left edge), then the
                topics. */}
            <div className="study-library-toolbar mt-6 flex flex-wrap items-center gap-2 max-[700px]:relative max-[700px]:[&_.relative:has(>[data-level=root])]:static [&>:last-child]:contents min-[701px]:[&>label]:flex-[1_1_240px]">
              <ListSearch value={query} onChange={setQuery} label="Search all sessions" />
              {/* The AI writes a session on the topic the student types. */}
              <StartSessionButton onClick={() => setBuilding(true)} />
              <FilterMenu
                facets={[
                  {
                    key: 'status',
                    label: 'Status',
                    icon: <StatusIcon status="in-progress" size={16} />,
                    selected: statusFilter ? [statusFilter] : [],
                    options: SESSION_STATUSES.map((f) => ({
                      id: f.id,
                      label: f.label,
                      icon:
                        f.id === 'not-started' ? (
                          <span className="size-3 rounded-full border-[1.5px] border-status" />
                        ) : (
                          <StatusIcon status={f.id} size={14} />
                        ),
                    })),
                  },
                ]}
                chips={SESSION_STATUSES.filter((f) => f.id === statusFilter).map((f) => ({
                  key: f.id,
                  label: f.label,
                  remove: () => setStatus(null),
                }))}
                onToggle={(_, id) => setStatus(statusFilter === id ? null : (id as LessonStatus))}
                onClear={() => setStatus(null)}
              />
            </div>
            <div className="mt-5">
              <ChapterTabs
                value={chapter}
                onChange={(c) => navigate(libraryUrl(c, statusFilter, query), { replace: true })}
                // How many sessions each topic has, like the Question Bank's counts
                count={sessionCount}
                all={{
                  label: 'All',
                  count: CHAPTERS.reduce((n, c) => n + sessionCount(c), 0),
                  onSelect: () =>
                    navigate(libraryUrl(null, statusFilter, query), { replace: true }),
                }}
              />
            </div>
            {/* What's in progress, For you and finished; a search or filter goes straight to the
                library. */}
            {!query.trim() && !statusFilter && (
              <div>
                <Suspense fallback={null}>
                  <BuiltSessions onOpen={openLesson} />
                </Suspense>
                <Suspense fallback={null}>
                  <SessionsOverview onOpenLesson={openLesson} />
                </Suspense>
              </div>
            )}
            <div className="mt-3">
              {/* A search, or All: every topic with any, each under its name */}
              {query.trim() || !chapter ? (
                <SessionSearchResults
                  current={chapter}
                  query={query}
                  status={statusFilter}
                  onOpen={openLesson}
                />
              ) : (
                <CurriculumSections
                  curriculum={CURRICULA[chapter]}
                  status={statusFilter}
                  onOpen={openLesson}
                />
              )}
            </div>
          </div>
        )}
      </main>
    </div>
  )
}
