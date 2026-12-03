import { pageOf } from './routes'

// The page a visit lands on. Its file starts loading with the app's, as the entry runs, rather than
// after the app has arrived and rendered: on a slow connection that wait is a round trip with the
// line idle. Settles, never rejects, once the file is here: a failed load is the page's own to
// report when it renders (lib/lazyPage).
const page = typeof window === 'undefined' ? null : pageOf(window.location.pathname)
export const landing = Promise.allSettled([
  page === 'question-bank' || page === 'paper-lbo'
    ? import('@/components/questions/QuestionBank')
    : page === 'report-card' || page === 'path'
      ? import('@/components/home/Home')
      : null,
])
