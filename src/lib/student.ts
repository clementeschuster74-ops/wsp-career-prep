// The student: placeholders for the name and school until sign-in carries their own (Progress's
// greeting, the sidebar's profile), and when they joined: their first visit in this browser.
export const STUDENT_NAME = 'John Doe'
export const STUDENT_SCHOOL = 'Wall Street Prep University'
export const STUDENT_INITIALS = STUDENT_NAME.split(' ')
  .map((w) => w[0])
  .join('')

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
