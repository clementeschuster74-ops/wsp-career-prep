import {
  ChevronDown,
  CircleDashed,
  CircleOff,
  Flame,
  MessagesSquare,
  PenLine,
  Repeat,
  type LucideIcon,
} from 'lucide-react'
import { useId, type ReactNode, type SVGProps } from 'react'
import { COACH_BUBBLE, COACH_SPARKLES } from '@/components/shared/CoachMark'
import { isOwn } from '@/data/progress'
import { DIFFICULTIES, type Difficulty, type Question } from '@/data/questionMeta'
import { TIER_LABEL, type ListTier, type ScoreBand, type Tag } from '@/data/questionMeta'
import { cn } from '@/lib/utils'

// Small dark label beside its child on hover and keyboard focus: above or below it (or from its
// left or right edge, where a centered one could run off a phone screen), or to its left where rows
// would clip it. The child carries the accessible name itself; the bubble is decoration, unless it
// has an `id` for the child's aria-describedby. It fades in after a 150ms pause, and out at once.
// `wrap` lets a sentence-long note run onto more lines instead of one. It steps aside while the
// button it labels has its menu open.
export function Tooltip({
  label,
  side = 'top',
  id,
  wrap = false,
  children,
}: {
  label: string
  side?: 'top' | 'top-start' | 'top-end' | 'left' | 'bottom' | 'bottom-start' | 'bottom-end'
  id?: string
  wrap?: boolean
  children: ReactNode
}) {
  return (
    <span className="group/tip relative inline-flex">
      {children}
      <span
        id={id}
        role={id ? 'tooltip' : undefined}
        aria-hidden={id ? undefined : true}
        className={cn(
          'pointer-events-none absolute z-30 rounded-md bg-ink-strong px-2 py-1 text-[11px] font-medium text-on-ink opacity-0 transition-opacity group-focus-within/tip:opacity-100 group-focus-within/tip:delay-150 group-hover/tip:opacity-100 group-hover/tip:delay-150 group-has-[[aria-expanded=true]]/tip:hidden',
          wrap ? 'w-max max-w-[min(240px,calc(100vw-32px))] leading-snug' : 'whitespace-nowrap',
          side === 'top'
            ? 'bottom-full left-1/2 mb-1.5 -translate-x-1/2'
            : side === 'top-start'
              ? 'bottom-full left-0 mb-1.5'
              : side === 'top-end'
                ? 'right-0 bottom-full mb-1.5'
                : side === 'bottom'
                  ? 'top-full left-1/2 mt-1.5 -translate-x-1/2'
                  : side === 'bottom-start'
                    ? 'top-full left-0 mt-1.5'
                    : side === 'bottom-end'
                      ? 'top-full right-0 mt-1.5'
                      : 'top-1/2 right-full mr-1.5 -translate-y-1/2',
        )}
      >
        {label}
      </span>
    </span>
  )
}

const LEVEL: Record<Difficulty, { bars: number; color: string }> = {
  easy: { bars: 1, color: 'text-level-easy' },
  medium: { bars: 2, color: 'text-level-medium' },
  hard: { bars: 3, color: 'text-level-hard' },
}

// Three rising bars; how many are filled is the difficulty.
export function DifficultyIcon({ level, className }: { level: Difficulty; className?: string }) {
  const { bars, color } = LEVEL[level]
  return (
    <svg viewBox="0 0 14 14" aria-hidden="true" className={cn('size-3.5', color, className)}>
      {[
        { x: 1, h: 5 },
        { x: 5.5, h: 8.5 },
        { x: 10, h: 12 },
      ].map((b, i) => (
        <rect
          key={b.x}
          x={b.x}
          y={13 - b.h}
          width={3}
          height={b.h}
          rx={0.75}
          fill="currentColor"
          opacity={i < bars ? 1 : 0.22}
        />
      ))}
    </svg>
  )
}

// How often a question is asked for the role: a red flame for always, a blue loop for usually, a
// muted dashed circle for sometimes.
export function TierIcon({ tier, className }: { tier: ListTier; className?: string }) {
  const Icon = tier === 'always' ? Flame : tier === 'usually' ? Repeat : CircleDashed
  return (
    <Icon
      aria-hidden="true"
      className={cn(
        'size-3.5',
        tier === 'always'
          ? 'text-tier-always'
          : tier === 'usually'
            ? 'text-tier-usually'
            : 'text-icon-muted',
        className,
      )}
      strokeWidth={2}
    />
  )
}

// The study marks (Mastered, Weak, Starred) as drawn on the student's original platform: outlines
// on a 24-unit grid. When on, they take the mark's color, the crown and the star fill in (their
// first path, `fill`), the triangle stays an outline, and a pressed mark (.mark-icon) grows a little.
// `silver` is a mark that isn't on, on the study card: stroked with SilverDefs' gradient, with a
// glint (a copy of the strokes seen through a moving band, .mark-band) that crosses it once on
// hover or focus. Each icon has its own mask, so pointing at one mark moves only its glint.
// `solid` paths are filled, never stroked (the Coach glyph's sparkles).
const mark = (paths: string[], fill = false, solid: string[] = []) =>
  function MarkIcon({
    strokeWidth = 1.75,
    silver = false,
    className,
    ...props
  }: SVGProps<SVGSVGElement> & { silver?: boolean }) {
    const glint = useId()
    return (
      <svg
        viewBox="0 0 24 24"
        aria-hidden="true"
        fill="none"
        stroke="currentColor"
        strokeWidth={strokeWidth}
        strokeLinecap="round"
        strokeLinejoin="round"
        className={cn(silver && 'mark-silver', className)}
        {...props}
      >
        {silver && (
          <mask id={glint}>
            <g transform="rotate(25 12 12)">
              <rect
                className="mark-band"
                x="-6"
                y="-4"
                width="6"
                height="32"
                fill="url(#mark-soft)"
              />
            </g>
          </mask>
        )}
        {paths.map((d, i) => (
          <path key={d} d={d} className={fill && i === 0 ? 'mark-fill' : undefined} />
        ))}
        {solid.map((d) => (
          <path key={d} d={d} fill="currentColor" stroke="none" className="mark-solid" />
        ))}
        {silver && (
          <g stroke="#fff" mask={`url(#${glint})`}>
            {paths.map((d) => (
              <path key={d} d={d} />
            ))}
            {solid.map((d) => (
              <path key={d} d={d} fill="#fff" stroke="none" />
            ))}
          </g>
        )}
      </svg>
    )
  }

// The gradients the silver marks point to, drawn once where they are used (a gradient inside a
// display:none svg doesn't paint, so this svg is just 0 by 0). In the icons' 24-unit space, so a
// bare line (the crown's base, the triangle's stem) takes it too; the stop colors are in index.css.
export function SilverDefs() {
  return (
    <svg width="0" height="0" aria-hidden="true" focusable="false" className="absolute">
      <linearGradient id="mark-silver" gradientUnits="userSpaceOnUse" x1="3" y1="3" x2="21" y2="21">
        <stop offset="0" className="mark-silver-mid" />
        <stop offset="0.22" className="mark-silver-hi" />
        <stop offset="0.58" className="mark-silver-mid" />
        <stop offset="1" className="mark-silver-lo" />
      </linearGradient>
      <linearGradient id="mark-soft">
        <stop offset="0" stopColor="#000" />
        <stop offset="0.5" stopColor="#fff" />
        <stop offset="1" stopColor="#000" />
      </linearGradient>
    </svg>
  )
}
// The card's Ask Coach and More, silver like the marks until they are in use.
// oxlint-disable-next-line react/only-export-components -- mark() returns a component
export const CoachIcon = mark([COACH_BUBBLE], false, [COACH_SPARKLES])
// oxlint-disable-next-line react/only-export-components -- mark() returns a component
export const MoreIcon = mark([
  'M4 12a1 1 0 1 0 2 0 1 1 0 1 0-2 0',
  'M11 12a1 1 0 1 0 2 0 1 1 0 1 0-2 0',
  'M18 12a1 1 0 1 0 2 0 1 1 0 1 0-2 0',
])
// oxlint-disable-next-line react/only-export-components -- mark() returns a component
export const CrownIcon = mark(['M4 19 3 6l5 5 4-7 4 7 5-5-1 13H4Z', 'M5 19h14'], true)
// oxlint-disable-next-line react/only-export-components -- mark() returns a component
export const WeakIcon = mark(['M12 3 2.8 20h18.4L12 3Z', 'M12 9v5', 'M12 17.25h.01'])
// oxlint-disable-next-line react/only-export-components -- mark() returns a component
export const StarIcon = mark(
  [
    'm12 3 2.75 5.57 6.15.9-4.45 4.33 1.05 6.12L12 17.03l-5.5 2.89 1.05-6.12L3.1 9.47l6.15-.9L12 3Z',
  ],
  true,
)

// The student's tags as drawn everywhere (the toolbar, the filters, their chips and each row):
// `color` for the label, `mark` the brighter icon color, `tint` the on-state background, `filled`
// whether the icon fills in when on (the crown does; the triangle stays an outline), and `hint`
// what the toolbar's filter shows.
// oxlint-disable-next-line react/only-export-components -- the marks' table; TagIcon reads it, so moving it out would import in a circle
export const TAG_UI = {
  mastered: {
    icon: CrownIcon,
    mark: 'text-mark-mastered',
    filled: true,
    hint: 'Questions you marked mastered',
  },
  weak: {
    icon: WeakIcon,
    mark: 'text-mark-weak',
    filled: false,
    hint: 'Questions you marked weak',
  },
} as const satisfies Record<Tag, unknown>

// A tag's icon in its color (filled in when on, if TAG_UI says so).
export function TagIcon({ tag, on, className }: { tag: Tag; on: boolean; className?: string }) {
  const { icon: Icon, mark, filled } = TAG_UI[tag]
  return (
    <Icon
      aria-hidden="true"
      className={cn('size-3.5 shrink-0', mark, on && filled && 'fill-current', className)}
      strokeWidth={2}
    />
  )
}

// A score band as a progress ring, like the difficulty bars beside it: dashed while not drilled,
// a third and two thirds filled for Shaky and Almost There, a solid check for Nailed It. In the
// difficulty colors.
const BAND_FILL = { none: 0, shaky: 1 / 3, almost: 2 / 3, nailed: 1 } as const
const BAND_COLOR = {
  none: 'text-icon-muted',
  shaky: 'text-level-hard',
  almost: 'text-level-medium',
  nailed: 'text-level-easy',
} as const
export function ScoreDot({ band, className }: { band: ScoreBand; className?: string }) {
  // The inner pie: a circle of radius 2 drawn with a 4-wide stroke, dashed to the band's share.
  const c = 2 * Math.PI * 2
  return (
    <svg
      aria-hidden="true"
      viewBox="0 0 16 16"
      fill="none"
      className={cn('size-3.5 shrink-0', BAND_COLOR[band], className)}
    >
      {band === 'nailed' ? (
        <>
          <circle cx="8" cy="8" r="7.25" fill="currentColor" />
          <path
            d="m5 8.25 2 2 4-4.25"
            stroke="var(--color-surface)"
            strokeWidth="1.75"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        </>
      ) : (
        <>
          <circle
            cx="8"
            cy="8"
            r="6.5"
            stroke="currentColor"
            strokeWidth="1.5"
            strokeDasharray={band === 'none' ? '2.2 2.2' : undefined}
          />
          {band !== 'none' && (
            <circle
              cx="8"
              cy="8"
              r="2"
              stroke="currentColor"
              strokeWidth="4"
              strokeDasharray={`${c * BAND_FILL[band]} ${c}`}
              transform="rotate(-90 8 8)"
            />
          )}
        </>
      )}
    </svg>
  )
}

const DIFFICULTY_LABEL = Object.fromEntries(DIFFICULTIES.map((d) => [d.id, d.label]))

// A meta glyph on its own: the icon alone, its words in a tooltip on hover and as hidden text for
// screen readers. It isn't focusable, so a row gains no tab stops.
export function MetaIcon({ label, children }: { label: string; children: ReactNode }) {
  return (
    <Tooltip label={label} side="top-start">
      <span className="my-auto flex size-4 items-center justify-center">
        {children}
        <span className="sr-only">{label}</span>
      </span>
    </Tooltip>
  )
}

// How often it's asked for the role (when it's on the role's list), how hard it is, and how many
// wordings it has, as icons (the words are in their tooltips). Sits under the question. `hideWays`
// leaves out "N wordings", for pages that show it as a control of their own.
export function QuestionMeta({
  question: x,
  tier,
  notAsked,
  hideWays = false,
  className,
}: {
  question: Question
  tier?: ListTier | 'other'
  // "Not asked for Private Equity", for a question never asked for the role.
  notAsked?: string
  hideWays?: boolean
  className?: string
}) {
  return (
    <span className={cn('question-meta flex items-center gap-3 text-[13px] text-muted', className)}>
      {tier && tier !== 'other' && (
        <MetaIcon label={TIER_LABEL[tier].label}>
          <TierIcon tier={tier} className="size-4" />
        </MetaIcon>
      )}
      {notAsked && (
        <MetaIcon label={notAsked}>
          <CircleOff aria-hidden="true" className="size-4 text-icon-muted" strokeWidth={2} />
        </MetaIcon>
      )}
      {isOwn(x) &&
        // One the AI wrote for a session the student built says so, in words.
        ((x as { by?: string }).by === 'ai' ? (
          <span className="whitespace-nowrap">Written by AI</span>
        ) : (
          <MetaIcon label="Yours">
            <PenLine aria-hidden="true" className="size-4 text-icon-muted" strokeWidth={2} />
          </MetaIcon>
        ))}
      <MetaIcon label={DIFFICULTY_LABEL[x.difficulty]}>
        <DifficultyIcon level={x.difficulty} className="size-4" />
      </MetaIcon>
      {!hideWays && x.variants && x.variants.length > 0 && (
        <span className="flex items-center gap-1.5">
          <MessagesSquare aria-hidden="true" className="size-3.5 text-icon-muted" strokeWidth={2} />
          {x.variants.length + 1} wordings
        </span>
      )}
    </span>
  )
}

// A part of a question that opens in place ("N wordings", "Full answer"): an outlined chip whose
// chevron turns while it's open. The question page and each list row use it.
export function ToggleChip({
  icon: Icon,
  label,
  open,
  onToggle,
  controls,
}: {
  icon: LucideIcon
  label: string
  open: boolean
  onToggle: () => void
  controls: string
}) {
  return (
    <button
      type="button"
      aria-expanded={open}
      aria-controls={controls}
      onClick={onToggle}
      // Plain text like the meta beside it; the touch target gives it a 44px hit area without
      // making the line taller.
      className="touch-target flex min-h-7! items-center gap-1.5 rounded text-[13px] text-muted transition-colors hover:text-ink-strong"
    >
      <Icon aria-hidden="true" className="size-3.5 text-icon-muted" strokeWidth={2} />
      {label}
      <ChevronDown
        aria-hidden="true"
        className={cn(
          'size-3.5 text-icon-muted transition-transform duration-200 motion-reduce:transition-none',
          open && 'rotate-180',
        )}
        strokeWidth={2}
      />
    </button>
  )
}

// The other ways interviewers ask a question, revealed in place under it.
export function Wordings({
  id,
  variants,
  open,
  className,
}: {
  id: string
  variants: string[]
  open: boolean
  className?: string
}) {
  return (
    <div
      id={id}
      className={cn('answer-reveal', className)}
      data-open={open}
      aria-hidden={!open}
      inert={!open}
    >
      <section aria-label="Also asked as" className="answer-reveal-body">
        <ul className="mt-3 space-y-1.5">
          {variants.map((v) => (
            <li key={v} className="flex gap-2.5 text-[14px] leading-snug text-ink">
              <span
                aria-hidden="true"
                className="mt-[7px] size-1.5 shrink-0 rounded-full bg-icon-muted"
              />
              <span>{v}</span>
            </li>
          ))}
        </ul>
      </section>
    </div>
  )
}
