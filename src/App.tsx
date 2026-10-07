import { ArrowLeft } from 'lucide-react'
import { CoachMark } from '@/components/shared/CoachMark'
import { lazy, Suspense, useEffect, useState } from 'react'
import { ChapterTabs } from '@/components/home/ChapterTabs'
import { CurriculumSections, SessionSearchResults } from '@/components/home/CurriculumSections'
import { SESSION_STATUSES } from '@/data/sessionStatus'
import { FilterMenu } from '@/components/questions/FilterControls'
import { StatusIcon } from '@/components/home/CurriculumSections'
import type { LessonStatus } from '@/data/curriculum'
import { ForYouSessions } from '@/components/home/ForYouSessions'
import { RolePicker } from '@/components/shared/RolePicker'
import { PlaceholderPage } from '@/components/home/PlaceholderPage'
import { CoachWorkspace } from '@/components/coach/CoachWorkspace'
import { ResumeBuilder } from '@/components/resume/ResumeBuilder'
import { ListSearch } from '@/components/shared/ListSearch'
import { SearchDialog } from '@/components/search/SearchDialog'
import { SessionView } from '@/components/session/SessionView'
import { Sidebar } from '@/components/sidebar/Sidebar'
import { CURRICULA, type Chapter } from '@/data/curriculum'
import { useProgress } from '@/data/progress'
import { useRole } from '@/lib/role'
import { useWeakLessons } from '@/lib/weakLessons'
import { cn } from '@/lib/utils'
import { PAGES } from '@/data/nav'
import { findLesson, type SessionRef } from '@/data/sessions'
import { goToPage, rememberPlace } from '@/lib/lastPlace'
import { historyState, navigate, useLocation } from '@/lib/router'
import { PAGE_PATH, pageOf, subpath, topicFromSlug, topicSlug } from '@/lib/routes'

// The Question Bank carries ~2,000 questions, so it loads only when opened.
const QuestionBank = lazy(() =>
  import('@/components/questions/QuestionBank').then((m) => ({ default: m.QuestionBank })),
)
// Mock Interviews draw on the same questions too.
const MockInterviews = lazy(() =>
  import('@/components/mock/MockInterviews').then((m) => ({ default: m.MockInterviews })),
)
// The Report Card reads the same questions, so it loads on demand too.
const ReportCard = lazy(() =>
  import('@/components/report/ReportCard').then((m) => ({ default: m.ReportCard })),
)

// "Build your own session" is switched off for now. Its pieces are still in the repo
// (BuildSessionPanel, StartSessionButton, data/matching.ts, custom sessions in data/sessions.ts)
// if it comes back. The role picker and topic priority line (RolePriority, ROLES and priorityFor in
// data/curriculum.ts) and the How coaching works popover (HowCoachingWorks) are switched off the
// same way.
export default function App() {
  // The URL decides the page, the Study Sessions topic tab, and any open session (see lib/routes).
  const { path, params } = useLocation()
  const page = pageOf(path)
  const resumeActive = page === 'resume-builder' || page === 'networking'
  const interviewActive = page === 'mock-interviews' || page === 'coach'
  const sidebarPage =
    page === 'coach'
      ? 'mock-interviews'
      : page === 'paper-lbo' || page === 'practice-tools'
        ? 'question-bank'
        : page
  useEffect(() => {
    if (page === 'practice-tools') navigate('/questions', { replace: true })
  }, [page])
  const [resumeVisited, setResumeVisited] = useState(resumeActive)
  if (resumeActive && !resumeVisited) setResumeVisited(true)
  const topic = topicFromSlug(params.get('topic'))
  const chapter: Chapter = topic && topic !== 'all' ? topic : 'Accounting'
  const lessonId = page === 'coaching' ? subpath(path, 'coaching') : null
  const session: SessionRef | null =
    lessonId && findLesson(lessonId) ? { kind: 'lesson', lessonId } : null
  // The Study Sessions search, kept in the URL like the Question Bank's.
  const query = page === 'coaching' ? (params.get('q') ?? '') : ''
  // `sessionKey` remounts the chat each time a session is opened, so reopening starts it fresh.
  const [sessionKey, setSessionKey] = useState(0)
  const sessionsUrl = `${PAGE_PATH.coaching}?topic=${topicSlug(chapter)}`
  // `from` is a question just drilled, so the session can open on what that drill missed.
  // Opened from the Study Sessions page, its back arrow returns there as it was (filter, topic).
  const openLesson = (id: string, from?: string) => {
    navigate(`${PAGE_PATH.coaching}/${id}${from ? `?from=${encodeURIComponent(from)}` : ''}`, {
      state: page === 'coaching' && !lessonId ? { fromList: true } : undefined,
    })
    setSessionKey((k) => k + 1)
    window.scrollTo(0, 0)
  }
  const current = PAGES.find((p) => p.id === sidebarPage)!
  // Study Sessions, tailored: the role, the sessions teaching weak spots, and a filter (in the URL).
  const role = useRole()
  const progress = useProgress()
  const weak = useWeakLessons(progress)
  // For you is the default (no `show` in the URL); All sessions (show=all) browses the library by
  // topic, with a Status filter. An older link's show=in-progress (etc.) is All sessions with that
  // status.
  const rawShow = params.get('show')
  const forYou = !rawShow || rawShow === 'for-you'
  // The library (All sessions, or any search) rather than For you's picks.
  const library = !forYou || !!query.trim()
  const statusFilter: LessonStatus | null =
    SESSION_STATUSES.find((f) => f.id === (params.get('status') ?? rawShow))?.id ?? null
  const libraryUrl = (topic: Chapter, status: LessonStatus | null, q = '') =>
    `${PAGE_PATH.coaching}?topic=${topicSlug(topic)}${q ? `&q=${encodeURIComponent(q)}` : ''}&show=all${status ? `&status=${status}` : ''}`
  const showUrl = (all: boolean) =>
    all ? libraryUrl(chapter, statusFilter) : `${PAGE_PATH.coaching}?topic=${topicSlug(chapter)}`
  const setStatus = (status: LessonStatus | null) =>
    navigate(libraryUrl(chapter, status, query), { replace: true })
  // Search looks through the whole library (every topic, current one first), so from For you it
  // moves to All sessions; For you is a few picks, not a list to search.
  const setQuery = (q: string) =>
    navigate(forYou && !q ? showUrl(false) : libraryUrl(chapter, statusFilter, q), {
      replace: true,
    })
  // Search across study history: the sidebar's Search, or ⌘K / Ctrl+K anywhere.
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
  // A conversation opens at a message (`m`), from search.
  const openConversation = (id: string, conversation: string, at?: number) => {
    navigate(
      `${PAGE_PATH.coaching}/${id}?c=${encodeURIComponent(conversation)}${at !== undefined ? `&m=${at}` : ''}`,
    )
    setSessionKey((k) => k + 1)
  }
  // Remember where the student is in each section, for coming back to it from the sidebar.
  const search = params.toString()
  useEffect(() => rememberPlace(path, search), [path, search])

  return (
    <div className="app-shell flex min-h-screen">
      <Sidebar
        page={sidebarPage}
        onNavigate={(p) => goToPage(p, page)}
        onOpen={openLesson}
        onSearch={() => setSearching(true)}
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
        />
      )}
      <main
        className="app-workspace relative min-w-0 flex-1 px-6"
        data-interview={interviewActive || undefined}
        data-tool={page === 'paper-lbo' || undefined}
      >
        {interviewActive && (
          <div className="interview-modebar">
            <h1>
              <CoachMark className="size-7" />
              Interview Coach
            </h1>
            <button
              className="interview-action"
              type="button"
              onClick={() =>
                page === 'coach'
                  ? goToPage('mock-interviews', page, '/mock-interviews/new')
                  : navigate('/coach')
              }
            >
              {page === 'coach' ? (
                'Start mock interview'
              ) : (
                <>
                  <ArrowLeft size={16} />
                  Back to Coach
                </>
              )}
            </button>
          </div>
        )}
        {page === 'paper-lbo' && (
          <div className="tool-modebar">
            <button type="button" onClick={() => goToPage('question-bank', page)}>
              <ArrowLeft size={17} />
              Question Bank
            </button>
            <span>Paper LBO</span>
          </div>
        )}
        {interviewActive && (
          <div
            className="mock-mode"
            hidden={page !== 'mock-interviews'}
            inert={page !== 'mock-interviews'}
          >
            <Suspense
              fallback={<p className="pt-[47px] text-[13px] text-muted">Loading questions…</p>}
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
        {resumeActive || page === 'practice-tools' ? null : page === 'coach' ||
          page === 'paper-lbo' ? (
          <CoachWorkspace key={page} view={page} />
        ) : session ? (
          <SessionView
            key={sessionKey}
            session={session}
            focus={params.get('focus') ?? undefined}
            from={params.get('from') ?? undefined}
            conversation={params.get('c') ?? undefined}
            at={params.has('m') ? Number(params.get('m')) : undefined}
            // Another conversation (or a new one) reopens the session on it
            onOpenConversation={(id) => openConversation(lessonId!, id)}
            onBack={() =>
              historyState()?.fromList ? window.history.back() : navigate(sessionsUrl)
            }
            onOpenLesson={openLesson}
          />
        ) : page === 'question-bank' ? (
          <Suspense
            fallback={
              <p className="mx-auto max-w-[1024px] pt-[47px] text-[13px] text-muted">
                Loading questions…
              </p>
            }
          >
            <QuestionBank onOpenLesson={openLesson} />
          </Suspense>
        ) : page === 'report-card' ? (
          <Suspense
            fallback={
              <p className="mx-auto max-w-[1024px] pt-[47px] text-[13px] text-muted">Loading…</p>
            }
          >
            <ReportCard />
          </Suspense>
        ) : page === 'mock-interviews' ? null : page !== 'coaching' ? (
          <PlaceholderPage
            title={current.label}
            blurb={current.blurb}
            icon={current.icon}
            message={page === 'books' ? 'No books loaded' : undefined}
          />
        ) : (
          <>
            <div className="mx-auto max-w-[1024px] pt-[47px] pb-16">
              <div className="flex items-start justify-between gap-4">
                <h1 className="flex items-center gap-3 text-[26px] leading-8 font-semibold text-ink-strong">
                  <current.icon className="size-[26px] shrink-0" strokeWidth={1.75} />
                  {current.label}
                </h1>
                <RolePicker />
              </div>
              <div className="mt-6 flex flex-wrap items-center justify-between gap-3">
                {/* For you, or the whole library; status is a filter on the library */}
                <div role="tablist" aria-label="Show" className="flex gap-1">
                  {[
                    { label: 'For you', on: forYou, all: false },
                    { label: 'All sessions', on: !forYou, all: true },
                  ].map((t) => (
                    <button
                      key={t.label}
                      type="button"
                      role="tab"
                      aria-selected={t.on}
                      onClick={() => !t.on && navigate(showUrl(t.all), { replace: true })}
                      className={cn(
                        'h-9 rounded-full px-[17px] text-[14px] whitespace-nowrap transition-colors',
                        t.on
                          ? 'bg-tab font-medium text-ink-strong'
                          : 'text-track-inactive hover:bg-row hover:text-ink-strong',
                      )}
                    >
                      {t.label}
                    </button>
                  ))}
                </div>
              </div>
              {/* For you cuts across topics; All sessions browses the library a topic at a time.
                  The search box stays in one place for both, so typing on For you (which moves
                  to All sessions) keeps its focus. */}
              {library && (
                <div className="mt-5">
                  <ChapterTabs
                    size="small"
                    value={chapter}
                    onChange={(c) =>
                      navigate(libraryUrl(c, statusFilter, query), { replace: true })
                    }
                    // How many sessions each topic has, like the Question Bank's counts
                    count={(c) => CURRICULA[c].reduce((n, sec) => n + sec.lessons.length, 0)}
                  />
                </div>
              )}
              {/* Search and Filters, like the Question Bank's: Status, with what's on as a chip */}
              <div className={cn('flex flex-wrap items-center gap-2', library ? 'mt-4' : 'mt-5')}>
                <ListSearch value={query} onChange={setQuery} label="Search all sessions" />
                {library && (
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
                    onToggle={(_, id) =>
                      setStatus(statusFilter === id ? null : (id as LessonStatus))
                    }
                    onClear={() => setStatus(null)}
                  />
                )}
              </div>
              {library ? (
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
              ) : (
                <ForYouSessions
                  role={role}
                  weak={weak}
                  onOpen={openLesson}
                  onBrowse={() => navigate(showUrl(true), { replace: true })}
                />
              )}
            </div>
          </>
        )}
      </main>
    </div>
  )
}
