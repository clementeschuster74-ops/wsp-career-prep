import { lazy, Suspense, useEffect, useLayoutEffect, useRef, useState } from 'react'
import { useSaveFailed } from '@/data/progress'
import { ChapterTabs } from '@/components/home/ChapterTabs'
import { CurriculumSections, SessionSearchResults } from '@/components/home/CurriculumSections'
import { SESSION_STATUSES } from '@/data/sessionStatus'
import { FilterMenu } from '@/components/questions/FilterControls'
import { StatusIcon } from '@/components/home/CurriculumSections'
import type { LessonStatus } from '@/data/curriculum'
import { PlaceholderPage } from '@/components/home/PlaceholderPage'
import { Applications } from '@/components/applications/Applications'
import { CoachWorkspace } from '@/components/coach/CoachWorkspace'
import { CoachStart } from '@/components/coach/CoachStart'
import { Breadcrumb } from '@/components/shared/Breadcrumb'
import { RolePicker } from '@/components/shared/RolePicker'
import { ResumeBuilder } from '@/components/resume/ResumeBuilder'
import { ListSearch } from '@/components/shared/ListSearch'
import { SearchDialog } from '@/components/search/SearchDialog'
import { SessionView } from '@/components/session/SessionView'
import { Sidebar } from '@/components/sidebar/Sidebar'
import { BadgeWatcher } from '@/components/home/BadgeWatcher'
import { CHAPTERS, CURRICULA, type Chapter } from '@/data/curriculum'
import { isAIPage, PAGES } from '@/data/nav'
import { findLesson, type SessionRef } from '@/data/sessions'
import { goToPage, rememberPlace } from '@/lib/lastPlace'
import { goTo } from '@/lib/coachMode'
import { openCoach } from '@/lib/coachBridge'
import { play } from '@/lib/motion'
import { startView } from '@/lib/analytics'
import { navigate, useLocation } from '@/lib/router'
import { movedHome, PAGE_PATH, pageOf, subpath, topicFromSlug, topicSlug } from '@/lib/routes'

// The Question Bank carries ~2,000 questions, so it loads only when opened.
const QuestionBank = lazy(() =>
  import('@/components/questions/QuestionBank').then((m) => ({ default: m.QuestionBank })),
)
// Mock Interviews draw on the same questions too.
const MockInterviews = lazy(() =>
  import('@/components/mock/MockInterviews').then((m) => ({ default: m.MockInterviews })),
)
// Mock interview's catalog, and the study library's overview, read the same data.
const MockHome = lazy(() =>
  import('@/components/mock/MockHome').then((m) => ({ default: m.MockHome })),
)
const CommandCenter = lazy(() =>
  import('@/components/owner/CommandCenter').then((m) => ({ default: m.CommandCenter })),
)
const SessionsOverview = lazy(() =>
  import('@/components/coach/SessionLists').then((m) => ({ default: m.SessionsOverview })),
)
// Progress, the landing page, reads the same questions, so it loads on demand too.
// Home is the landing page: its code starts loading with the app, not after the first render.
const homeModule = import('@/components/home/Home')
const Home = lazy(() => homeModule.then((m) => ({ default: m.Home })))
// Once the first screen is up, fetch the other big pages in the background so they open fast:
// after the question data every page shares, so a page still loading it isn't slowed down.
const prefetch = () =>
  Promise.allSettled([import('@/data/focus'), import('@/data/questionIndex')]).then(() => {
    void import('@/data/demo')
    void import('@/components/questions/QuestionBank')
    void import('@/components/mock/MockInterviews')
    void import('@/components/mock/MockHome')
    void import('@/components/coach/SessionLists')
  })
if (typeof window !== 'undefined')
  window.addEventListener('load', () => (window.requestIdleCallback ?? setTimeout)(prefetch))

// "Build your own session" is switched off for now. Its pieces are still in the repo
// (BuildSessionPanel, StartSessionButton, data/matching.ts, custom sessions in data/sessions.ts)
// if it comes back. The role picker and topic priority line (RolePriority, ROLES and priorityFor in
// data/curriculum.ts) and the How coaching works popover (HowCoachingWorks) are switched off the
// same way.

// How many study sessions a topic has
const sessionCount = (c: Chapter) => CURRICULA[c].reduce((n, sec) => n + sec.lessons.length, 0)

// Progress lives only in this browser; when a save fails, say so while there is still time to back up.
function SaveWarning() {
  if (!useSaveFailed()) return null
  return (
    <p
      role="status"
      className="fixed inset-x-4 bottom-[max(1rem,env(safe-area-inset-bottom))] z-50 mx-auto max-w-md rounded-lg border border-card-border bg-card p-3 text-[13px] break-words text-ink-strong shadow-md"
    >
      Progress couldn’t be saved in this browser. Use Download backup to keep a copy.
    </p>
  )
}

export default function App() {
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
    lessonId && findLesson(lessonId) ? { kind: 'lesson', lessonId } : null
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
  const current = PAGES.find((p) => p.id === sidebarPage)!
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
  const [startKey, setStartKey] = useState(0)
  const newConversation = () => {
    goTo(PAGE_PATH.coach)
    setStartKey((k) => k + 1)
    requestAnimationFrame(() =>
      document.querySelector<HTMLElement>('.coach-start textarea')?.focus(),
    )
  }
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

  return (
    <div className="app-shell flex min-h-screen">
      <Sidebar
        page={sidebarPage}
        // AI Coach always opens on its start screen; the other pages pick up where you were.
        onNavigate={(p) => (p === 'coaching' ? goTo(PAGE_PATH.coach) : goToPage(p, sidebarPage))}
        onOpen={openLesson}
        onSearch={() => setSearching(true)}
        onNewConversation={newConversation}
      />
      <BadgeWatcher />
      <SaveWarning />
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
        className="app-workspace relative min-w-0 flex-1 px-6"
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
        {(resumeVisited || resumeActive) && (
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
        {coachVisited && <CoachWorkspace active={askActive} />}
        {resumeActive || page === 'practice-tools' || askActive ? null : page === 'coach' ? (
          <CoachStart key={startKey} onOpenLesson={openLesson} />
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
            title={current.label}
            icon={current.icon}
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
