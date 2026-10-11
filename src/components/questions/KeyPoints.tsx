import { TriangleAlert } from 'lucide-react'

const WATCH_OUT = /^Watch out:\s*/i

// A question's must-say points as bullets, with a trailing "Watch out:" trap called out in amber
// (the question page's answer, and an attached question's Key points).
export function KeyPointList({ points }: { points: string[] }) {
  return (
    <ul className="space-y-2">
      {points.map((point) => {
        const warn = WATCH_OUT.test(point)
        return (
          <li key={point} className="flex gap-3 text-[14.5px] leading-normal text-ink">
            {warn ? (
              <TriangleAlert
                aria-hidden="true"
                className="mt-[3px] size-3.5 shrink-0 text-level-medium"
                strokeWidth={2.25}
              />
            ) : (
              <span
                aria-hidden="true"
                className="mt-[8px] size-1.5 shrink-0 rounded-full bg-brand"
              />
            )}
            <span>
              {warn && <span className="font-medium text-ink-strong">Watch out: </span>}
              {point.replace(WATCH_OUT, '')}
            </span>
          </li>
        )
      })}
    </ul>
  )
}
