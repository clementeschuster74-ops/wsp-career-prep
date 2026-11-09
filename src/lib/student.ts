import { dayKey } from '@/data/dayKey'
import { useLearner } from './learner'

// The student: the name they gave on the welcome screen (empty when they skipped it), and when
// they joined: their first visit in this browser. Progress's greeting and the sidebar's profile
// show them. Nothing is made up for a student who gave no name: the greeting leaves it out and
// the profile calls them just "Student".
export const useStudentName = () => useLearner().name
export const profileName = (name: string) => name || 'Student'
export const initials = (name: string) =>
  Array.from(name.split(' ').filter(Boolean), (w) => Array.from(w)[0])
    .slice(0, 2)
    .join('')
    .toUpperCase()

function joinedAt() {
  const now = dayKey(Date.now())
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
