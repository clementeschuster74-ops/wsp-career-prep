import { cn } from '@/lib/utils'
import coachMark from '@/assets/coach-mark.png'

export function CoachMark({ className }: { className?: string }) {
  return (
    <img
      src={coachMark}
      className={cn('aspect-square shrink-0 object-contain', className)}
      width={24}
      height={24}
      alt=""
      aria-hidden="true"
    />
  )
}
