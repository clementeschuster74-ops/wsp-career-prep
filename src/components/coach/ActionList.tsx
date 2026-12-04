import { Clock, type LucideIcon } from 'lucide-react'
import { useId, type ReactNode } from 'react'

// A short list of actions above the composer, like a chat app's starters.
export function ActionList({
  title,
  hideTitle = false,
  children,
}: {
  title: string
  // Named for screen readers only, when the rows speak for themselves.
  hideTitle?: boolean
  children: ReactNode
}) {
  const id = useId()
  return (
    <section className="coach-actions enter-fade" aria-labelledby={id}>
      <div className="coach-actions-head">
        <h2 id={id} className={hideTitle ? 'sr-only' : undefined}>
          {title}
        </h2>
      </div>
      <ul>{children}</ul>
    </section>
  )
}

// One action: a small muted icon and the title, which wraps rather than cuts. A mock suggestion adds
// its length with a clock. `hidden` is said to screen readers only (where it stands, and when).
export function ActionRow({
  icon: Icon,
  title,
  time,
  hidden,
  onClick,
}: {
  icon: LucideIcon
  title: string
  time?: string
  hidden?: string
  onClick: () => void
}) {
  return (
    <li>
      <button type="button" className="coach-action" onClick={onClick}>
        <span className="coach-action-icon">
          <Icon className="size-[18px]" strokeWidth={2} aria-hidden="true" />
        </span>
        <span className="min-w-0 flex-1">
          <span className="block">{title}</span>
          {time && (
            <span className="coach-action-meta">
              <Clock className="size-3.5" strokeWidth={2} aria-hidden="true" />
              {time}
            </span>
          )}
          {hidden && <span className="sr-only">, {hidden}</span>}
        </span>
      </button>
    </li>
  )
}
