import { useLayoutEffect, useRef } from 'react'
import { play } from '@/lib/motion'
import { cn } from '@/lib/utils'

// A lazy part's stand-in while its code loads: quiet Row-tint bars laid out like what's coming
// (`bars` are each bar's size and spacing classes), so nothing jumps when it arrives. It fades in,
// and what replaces it fades in over the same spot (its parent, once it unmounts).
export function Skeleton({
  label,
  bars,
  className,
}: {
  label: string
  bars: string[]
  className?: string
}) {
  const ref = useRef<HTMLDivElement>(null)
  useLayoutEffect(() => {
    const parent = ref.current?.parentElement
    return () => play(parent, [{ opacity: 0 }, { opacity: 1 }])
  }, [])
  return (
    <div ref={ref} role="status" aria-label={label} className={cn('enter-fade', className)}>
      {bars.map((bar, i) => (
        <div key={i} aria-hidden="true" className={cn('rounded-lg bg-row', bar)} />
      ))}
    </div>
  )
}
