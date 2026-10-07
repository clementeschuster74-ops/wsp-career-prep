import { cn } from '@/lib/utils'

export function CoachMark({ className }: { className?: string }) {
  return (
    <svg
      viewBox="0 0 32 32"
      fill="none"
      className={cn('aspect-square shrink-0', className)}
      width={24}
      height={24}
      aria-hidden="true"
    >
      <path
        d="M19.3 6.1A11.5 11.5 0 0 0 5.4 22.4L3.5 29l6.6-1.9A11.5 11.5 0 0 0 26 15"
        stroke="currentColor"
        strokeWidth="2"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
      <path
        d="m23.3 3.7 1.5 3.7 3.7 1.5-3.7 1.5-1.5 3.7-1.5-3.7-3.7-1.5 3.7-1.5ZM28.7.5l.8 1.9 1.9.8-1.9.8-.8 1.9-.8-1.9-1.9-.8 1.9-.8Z"
        fill="currentColor"
      />
    </svg>
  )
}
