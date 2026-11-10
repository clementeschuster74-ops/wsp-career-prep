import type { CSSProperties } from 'react'
import { flameStage } from '@/data/activity'

// Scott's fire: a three-tone flame (the flame, a hotter flame inside it, the core) that builds like a
// real fire as the run grows (flameStage). It starts as an ember, and every ten days in a row it
// steps up: a weak flame, a full flame, a fire with side tongues that starts to sway and throw
// sparks, then the fire burning on a branch, on crossed branches, a blaze, a blaze on two crossed
// logs, and at a hundred days a bigger, blue blaze on the logs with licks flying off it. With no
// run it is out: a small flame's faint, hollow outline. With a run it is grey until today is
// practiced, and lights while its button is hovered or its details are open. Colors, glow and
// motion are `.streak-flame` in index.css. The number beside it carries the count; the look only
// echoes it.
const CALM = [
  'M24 4C26 12 36 17 36 29C36 37 30.6 44 24 44C17.4 44 12 37 12 29C12 23 15 19 17 16C18 19 19.5 20.5 21 21C20 15 21 9 24 4Z',
  'M24 19C25.5 24 31 26.5 31 33C31 39 28 43 24 43C20 43 17 39 17 33C17 29.5 18.5 27 20 25.5C20.5 27.5 21.5 28.5 22.5 29C22 25.5 22.5 22 24 19Z',
  'M24 31C25.2 33.5 28 35 28 38.2C28 41 26.2 43 24 43C21.8 43 20 41 20 38.2C20 35 22.8 33.5 24 31Z',
]
const FIRE = [
  'M25 2C26 9 33 12 34 19C35.5 17.5 37 15 37.5 12C41 17 42 23 41 29C40 38 33 45 24 45C15 45 7.5 38 7 29C6.6 23 8 18 11 14C11.5 18 13 20.5 15.5 22C15 14 19 7 25 2Z',
  'M24.5 15C25.5 20 30 22 31 27C32 26 32.8 24.5 33 23C35 26 35.5 30 35 33.5C34 40 30 44 24 44C18 44 13.5 40 13 33.5C12.8 30 13.8 27 15.5 25C16 27.5 17 29 18.5 30C18.5 24.5 20.5 19 24.5 15Z',
  'M24 28C25 31 29 33 29 38C29 41.5 26.8 44 24 44C21.2 44 19 41.5 19 38C19 36 19.8 34.5 21 33.5C21.3 34.8 21.9 35.5 22.7 35.9C22.4 33.2 22.8 30.4 24 28Z',
]
const BLAZE = [
  'M26 1C25 6 29 9 32 12C33 10 33.5 8 33 6C38 9 40 14 39.5 19C41 18 42.5 16 43 13.5C46 19 47 25 45.5 31C43.5 40 35 46 24 46C13 46 4.5 40 2.5 31C1.3 25.5 2.5 20 5 16C5.5 19 7 21 9 22C8 17 9.5 12 13 8.5C13.5 11.5 15 14 17.5 15.5C17 9.5 20.5 4 26 1Z',
  'M25 13C24.5 17 27.5 19 29.5 21.5C30.3 20.2 30.6 18.8 30.5 17.5C34 20 35.5 24 35 28C36 27.3 36.8 26 37.2 24.5C39 28 39.3 32 38 35.5C36 41.5 30.5 45 24 45C17.5 45 12 41.5 10 35.5C8.8 31.8 9.3 28 11 25C11.5 27.2 12.6 28.6 14 29.4C13.6 25.6 14.8 22 17.5 19.5C18 21.8 19 23.6 20.6 24.8C20.4 20.2 21.8 16 25 13Z',
  'M24.5 26C24.3 29 26.6 30.5 28 32.5C28.6 31.6 28.9 30.6 28.8 29.6C31.2 31.6 32.4 34.6 31.6 37.8C30.8 42 27.8 45 24 45C20.2 45 17.2 42 16.4 37.8C15.9 35 16.6 32.4 18.2 30.6C18.5 32.2 19.3 33.3 20.4 34C20.2 31 21.6 28 24.5 26Z',
]
// Each spark is its center and radius; a look shows the first few
const SPARKS = [
  [41, 5, 1.3],
  [3, 13, 1.5],
  [17, 2, 1.2],
  [46, 12, 1],
]
const LICKS = [
  'M8 2C9.5 4 10.5 5.5 9.5 7.3C8.6 8.7 6.6 8.5 6 7C5.5 5.7 6.8 4 8 2Z',
  'M35 0.5C36.1 2 36.8 3.2 36.1 4.5C35.4 5.6 33.9 5.4 33.5 4.3C33.1 3.3 34.1 2 35 0.5Z',
]

// What the fire burns on, drawn in front of its base. A branch is a bent stick with a cut end and a
// thinner fork reaching out past the flame; a log has a shaded underside, two strokes of grain and
// a cut end with a ring.
const branch = (
  <>
    <path className="branch fork" d="M34 42.2L41.5 36.5" />
    <path className="branch" d="M5 46.5L26 43.2L43 41" />
    <circle className="wood-end" cx="5" cy="46.5" r="1.1" />
  </>
)
const log = (
  <>
    <rect className="wood" x="7" y="37" width="34" height="8" rx="4" />
    <path className="bark" d="M7.3 42.5H40.7A4 4 0 0 1 37 45H11A4 4 0 0 1 7.3 42.5Z" />
    <path className="grain" d="M12 39.8h5M21 41h6" />
    <ellipse className="wood-end" cx="38" cy="41" rx="2.4" ry="3.4" />
    <ellipse className="grain" cx="38" cy="41" rx="1" ry="1.5" />
  </>
)
const mirrored = 'translate(48 0) scale(-1 1)'
// The fire's base sinks behind its fuel (a look's `lift`), so it burns on the wood, not above it; a
// branch on its own lies flatter, under the whole base.
const FUEL = {
  twig: <g transform="rotate(4 24 43.6)">{branch}</g>,
  twigs: (
    <>
      <g className="behind" transform={mirrored}>
        {branch}
      </g>
      {branch}
    </>
  ),
  logs: (
    <>
      <g className="behind" transform="rotate(14 24 41)">
        {log}
      </g>
      <g transform={`rotate(-14 24 41) ${mirrored}`}>{log}</g>
    </>
  ),
}

// One look per stage. `scale` sizes the whole icon and `fit` the flame inside it, about its base;
// `lift` raises the flame onto its fuel. `heat` picks the three tones and `glow` the halo.
const LOOKS: {
  scale: number
  flame: string[]
  fit?: number
  lift?: number
  heat?: 1 | 2 | 3 | 4
  fuel?: keyof typeof FUEL
  sparks?: number
  licks?: boolean
  glow?: 1 | 2
  motion?: 'sway' | 'lash'
}[] = [
  { scale: 0.9, flame: CALM, fit: 0.7 },
  { scale: 0.9, flame: CALM, fit: 0.5, heat: 1 },
  { scale: 0.95, flame: CALM, fit: 0.75, heat: 1 },
  { scale: 1, flame: CALM, heat: 1 },
  { scale: 1.05, flame: FIRE, fit: 0.88, heat: 2 },
  { scale: 1.1, flame: FIRE, heat: 2, motion: 'sway' },
  { scale: 1.15, flame: FIRE, heat: 2, motion: 'sway', sparks: 2, glow: 1 },
  {
    scale: 1.2,
    flame: FIRE,
    fit: 0.9,
    lift: 1,
    heat: 2,
    motion: 'sway',
    sparks: 2,
    glow: 1,
    fuel: 'twig',
  },
  {
    scale: 1.2,
    flame: FIRE,
    fit: 0.9,
    lift: 1.5,
    heat: 2,
    motion: 'sway',
    sparks: 2,
    glow: 1,
    fuel: 'twigs',
  },
  {
    scale: 1.25,
    flame: BLAZE,
    fit: 0.86,
    lift: 2,
    heat: 3,
    motion: 'sway',
    sparks: 3,
    glow: 1,
    fuel: 'twigs',
  },
  {
    scale: 1.3,
    flame: BLAZE,
    fit: 0.84,
    lift: 7,
    heat: 3,
    motion: 'lash',
    sparks: 4,
    glow: 2,
    fuel: 'logs',
  },
  {
    scale: 1.5,
    flame: BLAZE,
    fit: 0.84,
    lift: 7,
    heat: 4,
    motion: 'lash',
    sparks: 4,
    glow: 2,
    fuel: 'logs',
    licks: true,
  },
]

// Sparks and licks rise one after another
const nth = (i: number) => ({ '--i': i }) as CSSProperties

export function StreakFlame({ lit, size, run }: { lit: boolean; size: number; run: number }) {
  const stage = flameStage(run)
  const {
    scale,
    flame,
    fit = 1,
    lift = 0,
    heat,
    fuel,
    sparks = 0,
    licks,
    glow,
    motion,
  } = LOOKS[stage]
  const px = Math.round(size * scale)
  return (
    <svg
      className="streak-flame"
      data-lit={lit ? '' : undefined}
      data-heat={heat}
      data-glow={glow}
      data-motion={motion}
      width={px}
      height={px}
      viewBox="0 0 48 48"
      aria-hidden="true"
    >
      {SPARKS.slice(0, sparks).map(([cx, cy, r], i) => (
        <circle key={i} className="spark" style={nth(i)} cx={cx} cy={cy} r={r} />
      ))}
      {licks && LICKS.map((d, i) => <path key={d} className="lick" style={nth(i)} d={d} />)}
      <g transform={`translate(24 ${45 - lift}) scale(${fit}) translate(-24 -45)`}>
        {stage === 0 ? (
          <path className="out" d={flame[0]} />
        ) : (
          flame.map((d, i) => <path key={d} className={`tone-${i + 1}`} d={d} />)
        )}
      </g>
      {fuel && FUEL[fuel]}
    </svg>
  )
}
