import type { ReactNode } from 'react'
import { QuestionRow } from '@/components/questions/QuestionRow'
import type { Role } from '@/data/curriculum'
import { useProgress } from '@/data/progress'
import type { Question } from '@/data/questions'
import { tierOf } from '@/data/relevance'
import { useDepth } from '@/lib/role'

// The Question Bank's default view: the questions that matter most for the role, as one list in
// the chosen sort (by topic, then number, by default), as the filters leave them. Each row says how
// often it's asked. A study set shows its questions the same way, labeled with its name.
export function YourList({
  label = 'Your list',
  role,
  questions,
  quickId,
  onQuickToggle,
  onOpen,
}: {
  label?: string
  role: Role
  questions: Question[]
  quickId: string | null
  onQuickToggle: (id: string | null) => void
  onOpen: (x: Question) => void
}) {
  const progress = useProgress()
  const depth = useDepth()
  return (
    <ul aria-label={label} className="mt-5 divide-y divide-card-border border-y border-card-border">
      {questions.map((x) => (
        <QuestionRow
          key={x.id}
          question={x}
          tier={tierOf(role, depth, x)}
          starred={!!progress.starred[x.id]}
          tag={progress.tags[x.id]}
          drill={progress.drills[x.id]}
          note={progress.notes[x.id]}
          quickOpen={quickId === x.id}
          onQuickToggle={(on) => onQuickToggle(on ? x.id : null)}
          onOpen={() => onOpen(x)}
        />
      ))}
    </ul>
  )
}

// An empty list (no sets, no questions of your own, a set with nothing in it): what's missing, one
// line on how to fill it, and its one action.
export function EmptyList({
  title,
  children,
  action,
}: {
  title: string
  children?: ReactNode
  action?: ReactNode
}) {
  return (
    <div className="mx-auto mt-12 max-w-md text-center">
      <h2 className="text-[15px] font-semibold text-ink-strong">{title}</h2>
      {children && (
        <p className="mt-1.5 text-[13.5px] leading-normal text-pretty text-card-body">{children}</p>
      )}
      {action && <div className="mt-5 flex justify-center">{action}</div>}
    </div>
  )
}
