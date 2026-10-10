import { Plus } from 'lucide-react'
import type { ComponentProps } from 'react'
import { cn } from '@/lib/utils'

// Opens the "Build your own session" panel for a custom (off-curriculum) coaching session.
// With a topic, the label names it so the student's search becomes the session topic.
export function StartSessionButton({
  topic,
  variant = 'secondary',
  className,
  ...props
}: {
  topic?: string
  variant?: 'primary' | 'secondary'
} & Omit<ComponentProps<'button'>, 'children'>) {
  return (
    <button
      type="button"
      className={cn(
        'flex h-[35px] shrink-0 items-center gap-[6px] rounded-full px-3.5 text-[12.5px] font-medium whitespace-nowrap transition-colors',
        variant === 'primary'
          ? 'bg-ink-strong text-on-ink hover:bg-ink'
          : // Stays dark while the build panel it controls is open (aria-expanded).
            'border border-search-border bg-sidebar text-ink-strong hover:border-ink-strong hover:bg-ink-strong hover:text-on-ink aria-expanded:border-ink-strong aria-expanded:bg-ink-strong aria-expanded:text-on-ink',
        className,
      )}
      {...props}
    >
      <Plus className="size-[14px]" strokeWidth={2} />
      {topic ? <>Build a session on &ldquo;{topic}&rdquo;</> : 'Build your own session'}
    </button>
  )
}
