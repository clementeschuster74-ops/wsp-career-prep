import { useId } from 'react'

// Wall Street Prep's gradient for an SVG stroke or fill (.bg-wsp is the same for a box), top to
// bottom across a 0 to 100 viewBox. Put `defs` in the <svg> and `paint` as the stroke; the id is
// unique, since ids are page-wide.
export function useWspGradient() {
  const id = `wsp-${useId().replace(/[^a-zA-Z0-9-]/g, '')}`
  const defs = (
    <defs>
      <linearGradient id={id} gradientUnits="userSpaceOnUse" x1="50" y1="6" x2="50" y2="94">
        <stop offset="0" style={{ stopColor: 'var(--color-wsp-from)' }} />
        <stop offset="0.55" style={{ stopColor: 'var(--color-wsp-via)' }} />
        <stop offset="1" style={{ stopColor: 'var(--color-wsp-to)' }} />
      </linearGradient>
    </defs>
  )
  return { defs, paint: `url(#${id})` }
}
