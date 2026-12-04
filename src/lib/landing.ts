import { currentUrl } from './currentUrl'
import { pageOf, subpath } from './routes'

// The page a visit lands on. Its file starts loading with the app's rather than after the app has
// arrived and rendered: on a slow connection that wait is a round trip with the line idle. Asked
// for by the first file to run when the visit goes straight in (boot.ts), else as the log-in
// starts (main.tsx); the request is made once. The question bank is the exception: its files are
// six times the app's, and asked for together they would hold the app's frame back, so they
// follow the app's file. Settles, never rejects, once the file is here: a failed load is the
// page's own to report when it renders (lib/lazyPage).
const path = typeof window === 'undefined' ? null : currentUrl().pathname
const page = path === null ? null : pageOf(path)
export const LANDING =
  page === 'question-bank' || page === 'paper-lbo'
    ? 'bank'
    : page === 'report-card' || page === 'path'
      ? 'home'
      : page === 'applications'
        ? 'applications'
        : page === 'coaching'
          ? subpath(path!, 'coaching')
            ? 'session'
            : 'library'
          : page === 'coach'
            ? 'coach'
            : page === 'ask'
              ? 'ask'
              : null
const FILES = {
  bank: () => import('@/App').then(() => import('@/components/questions/QuestionBank')),
  home: () => import('@/components/home/Home'),
  applications: () => import('@/components/applications/Applications'),
  session: () => import('@/components/session/SessionView'),
  // The study library's lesson icons (CurriculumSections).
  library: () => import('@/data/lessonIcons'),
  coach: () => import('@/components/coach/CoachStart'),
  // The app's voice, which the Coach's frame waits for (CoachWorkspace).
  ask: () => import('@/lib/coachVoice'),
}
let asked: Promise<unknown> | undefined
export const landing = () => (asked ??= Promise.allSettled([LANDING && FILES[LANDING]()]))
