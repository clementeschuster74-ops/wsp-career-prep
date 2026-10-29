import type { LucideIcon } from 'lucide-react'
import type { ReactNode } from 'react'
import { QuestionRow } from '@/components/questions/QuestionRow'
import type { Role } from '@/data/curriculum'
import { useProgress } from '@/data/progress'
import type { Question } from '@/data/questions'
import { tierOf } from '@/data/relevance'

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
  return (
    <ul aria-label={label} className="question-list mt-5">
      {questions.map((x) => (
        <QuestionRow
          key={x.id}
          question={x}
          tier={tierOf(role, x)}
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
// short line on how to fill it, and its one action, centered in the space under the tabs. A page
// that wraps it in a column (QuestionBank) lets it take the room left and sit in the middle.
export function EmptyList({
  icon: Icon,
  title,
  children,
  action,
}: {
  icon?: LucideIcon
  title: string
  children?: ReactNode
  action?: ReactNode
}) {
  return (
    <div
      data-empty
      className="enter-fade mx-auto my-auto flex max-w-[26rem] flex-col items-center py-12 text-center"
    >
      {Icon && <Icon aria-hidden="true" className="mb-5 size-10 text-muted" strokeWidth={1.25} />}
      <h2 className="text-[20px] leading-7 font-semibold tracking-[-0.015em] text-ink-strong">
        {title}
      </h2>
      {children && (
        <p className="mt-2 text-[15px] leading-normal text-balance text-card-body">{children}</p>
      )}
      {action && <div className="mt-6 flex justify-center">{action}</div>}
    </div>
  )
}
