import { useLearner } from './learner'

// The student: the name they gave on the welcome screen (a placeholder when they skipped it),
// a placeholder school until sign-in carries their own, and when they joined: their first visit
// in this browser. Progress's greeting and the sidebar's profile show them.
const PLACEHOLDER_NAME = 'John Doe'
export const STUDENT_SCHOOL = 'Wall Street Prep University'

export const useStudentName = () => useLearner().name || PLACEHOLDER_NAME
export const initials = (name: string) =>
  Array.from(name.split(' ').filter(Boolean), (w) => Array.from(w)[0])
    .slice(0, 2)
    .join('')
    .toUpperCase()

function joinedAt() {
  const now = new Date().toISOString().slice(0, 10)
  try {
    const saved = localStorage.getItem('joined')
    if (saved && /^\d{4}-\d{2}-\d{2}$/.test(saved)) return saved
    localStorage.setItem('joined', now)
  } catch {
    // Storage can be blocked; today stands in for this visit.
  }
  return now
}
const [y, m] = joinedAt().split('-').map(Number)
export const STUDENT_JOINED = new Date(y, m - 1).toLocaleDateString('en-US', {
  month: 'short',
  year: 'numeric',
})
