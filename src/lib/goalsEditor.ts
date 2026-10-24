import { useRef, useState } from 'react'
import { flushSync } from 'react-dom'
import { saveGoals } from '@/data/plan'
import type { Role } from '@/data/curriculum'
import type { Progress } from '@/data/progress'
import { useGoals, type Goals } from './goals'
import { useHeightShift } from './motion'
import { setRole, useRole } from './role'

// The goals form's open state, shared by the cards that open it (Upcoming's interview, the weekly
// goal): the card eases to the form's height and back, so the page below doesn't jump; closing it
// puts focus back on the button that opened it; saving a new role, bank, date or weekly goal
// rebuilds the plan from that role's test.
export function useGoalsEditor(progress: Progress) {
  const goals = useGoals()
  const role = useRole()
  const [editing, setEditing] = useState(false)
  const opener = useRef<HTMLButtonElement>(null)
  const body = useHeightShift<HTMLDivElement>(editing)
  const close = () => {
    flushSync(() => setEditing(false))
    opener.current?.focus()
  }
  const save = (next: Goals, nextRole: Role) => {
    setRole(nextRole)
    saveGoals(goals, next, nextRole, progress, nextRole !== role)
    close()
  }
  return { editing, open: () => setEditing(true), close, save, opener, body }
}
