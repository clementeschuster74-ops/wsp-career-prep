import { pageOf, subpath } from './routes'

// The page a visit lands on. Its file starts loading with the app's, as the entry runs, rather than
// after the app has arrived and rendered: on a slow connection that wait is a round trip with the
// line idle. The question bank is the exception: its files are six times the app's, and asked for
// together they would hold the app's frame back, so they follow the app's file (the same request
// main.tsx makes). Settles, never rejects, once the file is here: a failed load is the page's own
// to report when it renders (lib/lazyPage).
const path = typeof window === 'undefined' ? null : (window.location.pathname ?? '/')
const page = path === null ? null : pageOf(path)
export const landing = Promise.allSettled([
  page === 'question-bank' || page === 'paper-lbo'
    ? import('@/App').then(() => import('@/components/questions/QuestionBank'))
    : page === 'report-card' || page === 'path'
      ? import('@/components/home/Home')
      : page === 'applications'
        ? import('@/components/applications/Applications')
        : page === 'coaching' && subpath(path!, 'coaching')
          ? import('@/components/session/SessionView')
          : null,
])
