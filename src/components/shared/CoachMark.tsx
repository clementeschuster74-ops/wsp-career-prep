import { cn } from '@/lib/utils'

// The Coach glyph on a 24-unit grid, the study marks' (MetaIcons' CoachIcon draws it silver on the
// question card): a speech bubble, stroked, and two sparkles, filled.
export const COACH_BUBBLE =
  'M14.475 4.575A8.625 8.625 0 0 0 4.05 16.8L2.625 21.75l4.95-1.425A8.625 8.625 0 0 0 19.5 11.25'
export const COACH_SPARKLES =
  'm17.475 2.775 1.125 2.775 2.775 1.125-2.775 1.125-1.125 2.775-1.125-2.775-2.775-1.125 2.775-1.125ZM21.525.375l.6 1.425 1.425.6-1.425.6-.6 1.425-.6-1.425-1.425-.6 1.425-.6Z'

export function CoachMark({ className }: { className?: string }) {
  return (
    <svg
      viewBox="0 0 24 24"
      fill="none"
      className={cn('aspect-square shrink-0', className)}
      width={24}
      height={24}
      aria-hidden="true"
    >
      <path
        d={COACH_BUBBLE}
        stroke="currentColor"
        strokeWidth="1.5"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
      <path d={COACH_SPARKLES} fill="currentColor" />
    </svg>
  )
}
