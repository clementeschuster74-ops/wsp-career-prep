import {
  ArrowsClockwiseIcon,
  BankIcon,
  BarbellIcon,
  BrainIcon,
  CalculatorIcon,
  CalendarCheckIcon,
  ChartLineIcon,
  ChartLineUpIcon,
  ChatCircleDotsIcon,
  CrownIcon,
  DiamondIcon,
  FactoryIcon,
  FireIcon,
  GameControllerIcon,
  HandshakeIcon,
  LightningIcon,
  LockKeyIcon,
  LockSimpleIcon,
  MicrophoneStageIcon,
  PuzzlePieceIcon,
  RocketIcon,
  ScalesIcon,
  SparkleIcon,
  SealCheckIcon,
  StarIcon,
  TableIcon,
  TrophyIcon,
  UserCircleIcon,
  type Icon as PhosphorIcon,
} from '@phosphor-icons/react'
import { createElement, useId } from 'react'
import type { BadgeKind } from '@/data/badges'
import { cn } from '@/lib/utils'

// A badge's emblem: a rounded hexagon with a silver frame and a dark inside, its icon in the middle
// in a blue to lime gradient, a few sparkles around it. Not earned yet: a soft grey silhouette with a
// lock in it.

// Each badge's own icon where it has one, else its kind's.
const BY_ID: [RegExp, PhosphorIcon][] = [
  [/^first-drill$/, ChatCircleDotsIcon],
  [/^first-nailed$/, SealCheckIcon],
  [/^first-study$/, BrainIcon],
  [/^first-mock$/, MicrophoneStageIcon],
  [/^technical-half-/, BarbellIcon],
  [/^technical-ready-/, LightningIcon],
  [/^ready-/, LockKeyIcon],
  [/^nailed-10$/, StarIcon],
  [/^nailed-50$/, RocketIcon],
  [/^nailed-150$/, DiamondIcon],
  [/^comeback$/, ArrowsClockwiseIcon],
  [/^superday$/, TrophyIcon],
  [/^flawless-mock$/, DiamondIcon],
  [/^first-game$/, PuzzlePieceIcon],
  [/^perfect-puzzle$/, SparkleIcon],
  [/^daily-puzzler$/, CalendarCheckIcon],
  [/^games-25$/, GameControllerIcon],
  // A category's own icon, as on its Question Drills tile
  [/^category-accounting$/, CalculatorIcon],
  [/^category-ev-/, ScalesIcon],
  [/^category-valuation$/, ChartLineUpIcon],
  [/^category-m-a$/, HandshakeIcon],
  [/^category-lbo-/, BankIcon],
  [/^category-financial-/, TableIcon],
  [/^category-corporate-/, ChartLineIcon],
  [/^category-brainteasers$/, PuzzlePieceIcon],
  [/^category-industry-/, FactoryIcon],
  [/^category-behavioral-/, UserCircleIcon],
]
const BY_KIND: Record<BadgeKind, PhosphorIcon> = {
  first: StarIcon,
  level: LockKeyIcon,
  category: CrownIcon,
  nailed: SealCheckIcon,
  learning: BrainIcon,
  streak: FireIcon,
  mock: TrophyIcon,
  game: PuzzlePieceIcon,
}
const iconFor = (id: string, kind: BadgeKind) =>
  BY_ID.find(([re]) => re.test(id))?.[1] ?? BY_KIND[kind]

// The shape says what kind of badge it is (all inside a 100 × 112 box): a hexagon for firsts, a
// shield for Report Card levels, a coin for Nailed counts and comebacks, a diamond for streaks, a
// star burst for mastering a category, a ribboned medal for interviews and learning.
type Shape = 'hexagon' | 'shield' | 'coin' | 'diamond' | 'burst' | 'medal'
const SHAPE_OF: Record<BadgeKind, Shape> = {
  first: 'hexagon',
  level: 'shield',
  nailed: 'coin',
  streak: 'diamond',
  category: 'burst',
  mock: 'medal',
  learning: 'medal',
  game: 'hexagon',
}
const burst = (() => {
  const pts: string[] = []
  for (let i = 0; i < 16; i++) {
    const a = (Math.PI * 2 * i) / 16 - Math.PI / 2
    const r = i % 2 ? 40 : 50
    pts.push(`${(50 + r * Math.cos(a)).toFixed(1)} ${(56 + r * Math.sin(a)).toFixed(1)}`)
  }
  return `M${pts.join(' L')} Z`
})()
const OUTLINE: Record<Shape, string> = {
  hexagon: 'M50 5 L91 28 L91 84 L50 107 L9 84 L9 28 Z',
  shield: 'M50 5 L89 17 L89 55 Q89 91 50 107 Q11 91 11 55 L11 17 Z',
  coin: 'M50 8 A48 48 0 1 1 49.9 8 Z',
  diamond: 'M50 5 L95 56 L50 107 L5 56 Z',
  burst,
  medal: 'M50 22 A42 42 0 1 1 49.9 22 Z',
}
// Where the icon sits (the medal hangs lower, under its ribbon).
const CENTER_Y: Record<Shape, number> = {
  hexagon: 56,
  shield: 54,
  coin: 56,
  diamond: 56,
  burst: 56,
  medal: 64,
}

// The metal: bronze, silver or gold by tier (Nailed 10 / 50 / 150, 3 / 7 / 14-day streaks, a role's
// Technical 50% / Technical 100% / Complete); silver for the rest, gold for the hardest (category mastery, Superday, a flawless mock).
const METALS = {
  bronze: ['#f6d2ae', '#b8743f', '#f2c08f', '#8a4c22'],
  silver: ['#f4f6f8', '#a9b2bb', '#eef1f4', '#8a949e'],
  gold: ['#fff4bf', '#d8a420', '#ffe78a', '#a77905'],
}
type Metal = keyof typeof METALS
function metalOf(id: string, kind: BadgeKind): Metal {
  if (/^(nailed-10|streak-3|technical-half-|first-game)/.test(id)) return 'bronze'
  if (/^(nailed-150|streak-14|ready-|superday|flawless-mock)/.test(id) || kind === 'category')
    return 'gold'
  return 'silver'
}

// A four-pointed sparkle centered on (x, y).
const sparkle = (x: number, y: number, r: number) =>
  `M${x} ${y - r} Q${x + r * 0.18} ${y - r * 0.18} ${x + r} ${y} Q${x + r * 0.18} ${y + r * 0.18} ${x} ${y + r} Q${x - r * 0.18} ${y + r * 0.18} ${x - r} ${y} Q${x - r * 0.18} ${y - r * 0.18} ${x} ${y - r} Z`

export function BadgeEmblem({
  id,
  kind,
  earned,
  next = false,
  size = 72,
}: {
  id: string
  kind: BadgeKind
  earned: boolean
  // The next one to earn: ringed in cyan, its icon showing
  next?: boolean
  size?: number
}) {
  // Safe inside url(#…) whatever form React gives the id
  const uid = useId().replace(/[^\w-]/g, '')
  const shape = SHAPE_OF[kind]
  const d = OUTLINE[shape]
  const metal = METALS[metalOf(id, kind)]
  const cy = CENTER_Y[shape]
  const gold = metal === METALS.gold
  return (
    <span
      aria-hidden="true"
      className="relative inline-flex shrink-0 justify-center"
      style={{ width: size, height: size * 1.12 }}
    >
      <svg viewBox="0 0 100 112" className="absolute inset-0 size-full overflow-visible">
        <defs>
          <linearGradient id={`frame-${uid}`} x1="0" y1="0" x2="1" y2="1">
            {metal.map((c, i) => (
              <stop key={i} offset={[0, 0.35, 0.6, 1][i]} stopColor={c} />
            ))}
          </linearGradient>
          {/* The icon: the theme blue bottom left to lime top right */}
          <linearGradient id={`icon-${uid}`} x1="0" y1="1" x2="1" y2="0">
            <stop offset="0" stopColor="#0b8ecc" />
            <stop offset="1" stopColor="#72ffab" />
          </linearGradient>
          <linearGradient id={`fill-${uid}`} x1="0" y1="0" x2="0" y2="1">
            <stop offset="0" stopColor="#163a55" />
            <stop offset="1" stopColor="#0c1e2c" />
          </linearGradient>
        </defs>
        {/* The medal's ribbon, behind it (earned only; not earned is just the ring) */}
        {shape === 'medal' && earned && (
          <path d="M34 0 L48 0 L56 26 L44 30 Z M66 0 L52 0 L44 26 L56 30 Z" fill="#0b8ecc" />
        )}
        {earned ? (
          <>
            <path
              d={d}
              fill={`url(#fill-${uid})`}
              stroke={`url(#frame-${uid})`}
              strokeWidth="7"
              strokeLinejoin="round"
            />
            {/* A thin inner ring and a few sparkles, like a struck medal; gold gets more */}
            <path
              d={d}
              fill="none"
              stroke="#ffffff"
              strokeOpacity="0.14"
              strokeWidth="1.5"
              strokeLinejoin="round"
              transform={`translate(50 ${cy}) scale(0.8) translate(-50 -${cy})`}
            />
            <path d={sparkle(30, cy - 24, 5)} fill="#e6ebef" />
            <path d={sparkle(72, cy + 18, 3.5)} fill="#e6ebef" opacity="0.8" />
            <path d={sparkle(70, cy - 26, 2.5)} fill="#e6ebef" opacity="0.6" />
            {gold && (
              <>
                <path d={sparkle(27, cy + 20, 3)} fill="#ffe78a" opacity="0.9" />
                <path d={sparkle(50, cy - 34, 2.5)} fill="#ffe78a" opacity="0.8" />
              </>
            )}
          </>
        ) : (
          // A soft silhouette; the next to earn ringed in cyan
          <path
            d={d}
            className={cn('fill-row', next ? 'stroke-brand' : 'stroke-card-border-hover')}
            strokeWidth="4"
            strokeLinejoin="round"
          />
        )}
      </svg>
      {/* Locked, big enough to read: a lock in it (the next to earn shows its own icon) */}
      {!earned && size >= 36 && (
        <span
          className={cn('absolute flex', next ? 'text-brand' : 'text-icon-faint')}
          style={{ top: `${(cy / 112) * 100}%`, transform: 'translateY(-50%)' }}
        >
          {createElement(next ? iconFor(id, kind) : LockSimpleIcon, {
            size: size * 0.34,
            weight: next ? 'duotone' : 'fill',
          })}
        </span>
      )}
      {earned && (
        <span
          className="absolute flex"
          style={{ top: `${(cy / 112) * 100}%`, transform: 'translateY(-50%)' }}
        >
          {createElement(iconFor(id, kind), {
            size: size * (shape === 'medal' || shape === 'burst' ? 0.36 : 0.42),
            weight: 'fill',
            // Painted with the gradient defined above (ids are page-wide)
            color: `url(#icon-${uid})`,
          })}
        </span>
      )}
    </span>
  )
}
