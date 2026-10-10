import { ArrowLeft } from 'lucide-react'
import { lazy, Suspense, useEffect, useLayoutEffect, useRef, useState } from 'react'
import { ChapterTabs } from '@/components/home/ChapterTabs'
import { CurriculumSections, SessionSearchResults } from '@/components/home/CurriculumSections'
import { SESSION_STATUSES } from '@/data/sessionStatus'
import { FilterMenu } from '@/components/questions/FilterControls'
import { StatusIcon } from '@/components/home/CurriculumSections'
import type { LessonStatus } from '@/data/curriculum'
import { PlaceholderPage } from '@/components/home/PlaceholderPage'
import { CoachWorkspace } from '@/components/coach/CoachWorkspace'
import { CoachStart } from '@/components/coach/CoachStart'
import { Breadcrumb } from '@/components/shared/Breadcrumb'
import { RolePicker } from '@/components/shared/RolePicker'
import { ResumeBuilder } from '@/components/resume/ResumeBuilder'
import { ListSearch } from '@/components/shared/ListSearch'
import { SearchDialog } from '@/components/search/SearchDialog'
import { Skeleton } from '@/components/shared/Skeleton'
import { SessionView } from '@/components/session/SessionView'
import { Sidebar } from '@/components/sidebar/Sidebar'
import { CURRICULA, type Chapter } from '@/data/curriculum'
import { isAIPage, PAGES } from '@/data/nav'
import { findLesson, type SessionRef } from '@/data/sessions'
import { goToPage, parkFocus, rememberPlace } from '@/lib/lastPlace'
import { goTo } from '@/lib/coachMode'
import { openCoach } from '@/lib/coachBridge'
import { play } from '@/lib/motion'
import { navigate, useLocation } from '@/lib/router'
import { PAGE_PATH, pageOf, subpath, topicFromSlug, topicSlug } from '@/lib/routes'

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
const SessionsOverview = lazy(() =>
  import('@/components/coach/SessionLists').then((m) => ({ default: m.SessionsOverview })),
)
// Progress, the landing page, reads the same questions, so it loads on demand too.
const ReportCard = lazy(() =>
  import('@/components/report/ReportCard').then((m) => ({ default: m.ReportCard })),
)
// Once the first screen is up, fetch the other big pages in the background so they open fast.
const prefetch = () => {
  void import('@/components/questions/QuestionBank')
  void import('@/components/mock/MockInterviews')
}
if (typeof window !== 'undefined')
  window.addEventListener('load', () => (window.requestIdleCallback ?? setTimeout)(prefetch))

// "Build your own session" is switched off for now. Its pieces are still in the repo
// (BuildSessionPanel, StartSessionButton, data/matching.ts, custom sessions in data/sessions.ts)
// if it comes back. The role picker and topic priority line (RolePriority, ROLES and priorityFor in
// data/curriculum.ts) and the How coaching works popover (HowCoachingWorks) are switched off the
// same way.
const leaveLbo = () => goToPage('question-bank', 'paper-lbo')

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
  const [resumeVisited, setResumeVisited] = useState(resumeActive)
  if (resumeActive && !resumeVisited) setResumeVisited(true)
  const [mockVisited, setMockVisited] = useState(page === 'mock-interviews')
  if (page === 'mock-interviews' && !mockVisited) setMockVisited(true)
  const [coachVisited, setCoachVisited] = useState(askActive)
  if (askActive && !coachVisited) setCoachVisited(true)
  // The Paper LBO stays loaded once opened, so it reopens at once on the case as it was left.
  const lboActive = page === 'paper-lbo'
  const [lboVisited, setLboVisited] = useState(lboActive)
  if (lboActive && !lboVisited) setLboVisited(true)
  // A request for the Coach from another page (a pin, lib/coachBridge) loads it in the background,
  // as pointing at the Question Bank's Paper LBO button loads that.
  useEffect(() => {
    const load = () => setCoachVisited(true)
    const loadLbo = () => setLboVisited(true)
    window.addEventListener('wsp-coach-request', load)
    window.addEventListener('wsp-paper-lbo-preload', loadLbo)
    return () => {
      window.removeEventListener('wsp-coach-request', load)
      window.removeEventListener('wsp-paper-lbo-preload', loadLbo)
    }
  }, [])
  const topic = topicFromSlug(params.get('topic'))
  const chapter: Chapter = topic && topic !== 'all' ? topic : 'Accounting'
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
  const libraryUrl = (topic: Chapter, status: LessonStatus | null, q = '') =>
    `${PAGE_PATH.coaching}?topic=${topicSlug(topic)}${q ? `&q=${encodeURIComponent(q)}` : ''}${status ? `&status=${status}` : ''}`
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
  // A new page (or study session) fades the workspace in once; a filter, search or step within a
  // page keeps it as it is.
  const main = useRef<HTMLElement>(null)
  const shown = useRef('')
  const view = `${page} ${lessonId ?? ''}`
  useLayoutEffect(() => {
    if (shown.current && shown.current !== view)
      play(main.current, [{ opacity: 0 }, { opacity: 1 }])
    shown.current = view
  }, [view])
  // Escape leaves the Paper LBO (inside its frame, coach/embedded.js sends the same back message),
  // but not from a field or mid-composition. Leaving, focus goes back to the Paper LBO button
  // (lib/lastPlace) unless it moved elsewhere. A layout effect, so it parks before the button mounts.
  useLayoutEffect(() => {
    const workspace = main.current
    if (!lboActive || !workspace) return
    const ours = (node: unknown) => node === document.body || workspace.contains(node as Node)
    const onKeyDown = (e: KeyboardEvent) => {
      const target = e.target as Element
      if (e.key !== 'Escape' || e.defaultPrevented || e.isComposing || !ours(target)) return
      if (!target.closest?.('input, textarea')) leaveLbo()
    }
    document.addEventListener('keydown', onKeyDown)
    return () => {
      document.removeEventListener('keydown', onKeyDown)
      if (ours(document.activeElement)) parkFocus(workspace)
    }
  }, [lboActive])

  return (
    <div className="app-shell flex min-h-screen">
      <Sidebar
        page={sidebarPage}
        // AI Coach always opens on its start screen; the other pages pick up where you were.
        onNavigate={(p) => (p === 'coaching' ? goTo(PAGE_PATH.coach) : goToPage(p, page))}
        onOpen={openLesson}
        onSearch={() => setSearching(true)}
        onNewConversation={newConversation}
      />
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
        data-tool={page === 'paper-lbo' || undefined}
      >
        {page === 'paper-lbo' && (
          <div className="tool-modebar">
            <button type="button" onClick={leaveLbo}>
              <ArrowLeft size={17} />
              Question Bank
            </button>
            <span>Paper LBO</span>
          </div>
        )}
        {mockVisited && (
          <div
            className="mock-mode"
            hidden={page !== 'mock-interviews'}
            inert={page !== 'mock-interviews'}
          >
            <Suspense
              fallback={
                !mockHome && (
                  <Skeleton
                    label="Loading questions"
                    className="mx-auto max-w-[820px] pt-3"
                    bars={['h-8 w-60', 'mt-8 h-6 w-3/4', 'mt-3 h-6 w-1/2']}
                  />
                )
              }
            >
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
        {coachVisited && <CoachWorkspace view="coach" active={askActive} />}
        {lboVisited && <CoachWorkspace view="paper-lbo" active={lboActive} />}
        {resumeActive || page === 'practice-tools' || askActive ? null : page === 'coach' ? (
          <CoachStart key={startKey} onOpenLesson={openLesson} />
        ) : lboActive ? null : session ? (
          <SessionView
            key={`${lessonId}:${sessionKey}`}
            session={session}
            focus={params.get('focus') ?? undefined}
            from={params.get('from') ?? undefined}
            conversation={params.get('c') ?? undefined}
            at={params.has('m') ? Number(params.get('m')) : undefined}
            // Another conversation (or a new one) reopens the session on it
            onOpenConversation={(id) => openConversation(lessonId!, id)}
            onOpenLesson={openLesson}
          />
        ) : page === 'question-bank' ? (
          <Suspense
            fallback={
              <Skeleton
                label="Loading questions"
                className="mx-auto max-w-[1120px] pt-[47px]"
                bars={[
                  'h-9 w-64',
                  'mt-8 h-8 w-56',
                  'mt-5 h-10',
                  'mt-5 h-16',
                  'mt-2 h-16',
                  'mt-2 h-16',
                  'mt-2 h-16',
                ]}
              />
            }
          >
            <QuestionBank onOpenLesson={openLesson} />
          </Suspense>
        ) : page === 'report-card' ? (
          <Suspense
            fallback={
              <Skeleton
                label="Loading progress"
                className="mx-auto max-w-[1024px] pt-10"
                bars={['h-8 w-44', 'mt-8 h-60', 'mt-8 h-44']}
              />
            }
          >
            <ReportCard />
          </Suspense>
        ) : page === 'mock-interviews' ? (
          mockHome && (
            <Suspense
              fallback={
                <Skeleton
                  label="Loading interviews"
                  className="mx-auto max-w-[1024px] pt-3"
                  bars={['h-8 w-60', 'mt-4 h-10 w-48', 'mt-6 h-28', 'mt-3 h-28', 'mt-3 h-28']}
                />
              }
            >
              <MockHome />
            </Suspense>
          )
        ) : page !== 'coaching' ? (
          <PlaceholderPage
            title={current.label}
            blurb={current.blurb}
            icon={current.icon}
            message={page === 'books' ? 'No books loaded' : undefined}
          />
        ) : (
          <div className="study-library mx-auto max-w-[1024px] pb-16">
            <Breadcrumb mode="study" current="All sessions">
              <span className="ml-auto max-[600px]:hidden">
                <RolePicker />
              </span>
            </Breadcrumb>
            <h1 className="mt-4">Study sessions</h1>
            {/* What's in progress, For you and finished; a search or filter goes straight to the
                library below. */}
            {!query.trim() && !statusFilter && (
              <div>
                <Suspense
                  fallback={
                    <Skeleton
                      label="Loading sessions"
                      bars={[
                        'mt-10 h-4 w-48',
                        'mt-2.5 h-14',
                        'mt-1 h-14',
                        'mt-7 h-4 w-56',
                        'mt-2.5 h-24',
                      ]}
                    />
                  }
                >
                  <SessionsOverview onOpenLesson={openLesson} />
                </Suspense>
              </div>
            )}
            {/* The whole library a topic at a time, with search and a Status filter */}
            <div className="study-library-toolbar mt-10 flex flex-wrap items-center justify-between gap-3">
              <h2 className="text-[18px] font-semibold text-ink-strong">All sessions</h2>
              <ListSearch value={query} onChange={setQuery} label="Search all sessions" />
            </div>
            <div className="mt-5">
              <ChapterTabs
                value={chapter}
                onChange={(c) => navigate(libraryUrl(c, statusFilter, query), { replace: true })}
                // How many sessions each topic has, like the Question Bank's counts
                count={(c) => CURRICULA[c].reduce((n, sec) => n + sec.lessons.length, 0)}
              />
            </div>
            {/* Filters, like the Question Bank's: Status, with what's on as a chip */}
            <div className="mt-4 flex flex-wrap items-center gap-2">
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
            <div className="mt-3">
              {query.trim() ? (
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
