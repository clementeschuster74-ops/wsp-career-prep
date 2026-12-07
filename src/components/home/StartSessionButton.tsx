import { Plus } from 'lucide-react'
import type { ComponentProps } from 'react'
import { cn } from '@/lib/utils'
import { primaryButton, secondaryButton } from '@/components/shared/buttons'

// Opens "Build your own session" (BuildSessionDialog) for a session on a topic of the student's.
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
        variant === 'primary'
          ? primaryButton
          : // Stays dark while the build panel it controls is open (aria-expanded).
            cn(
              secondaryButton,
              'border-search-border bg-sidebar text-ink-strong hover:border-ink-strong hover:bg-ink-strong hover:text-on-ink aria-expanded:border-ink-strong aria-expanded:bg-ink-strong aria-expanded:text-on-ink',
            ),
        'h-[35px] shrink-0 gap-[6px] font-medium',
        className,
      )}
      {...props}
    >
      <Plus className="size-[14px]" strokeWidth={2} />
      {topic ? <>Build a session on &ldquo;{topic}&rdquo;</> : 'Build your own session'}
    </button>
  )
}
