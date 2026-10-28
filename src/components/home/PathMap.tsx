import type { Icon as PhosphorIcon } from '@phosphor-icons/react'
import { Check, Trophy } from 'lucide-react'
import type { CSSProperties } from 'react'
import { ScoreDot } from '@/components/questions/MetaIcons'
import { Bar } from '@/components/report/Dashboard'
import { ICON_FILLS } from '@/data/curriculum'
import type { Item, Stage, StageId } from '@/data/path'
import { navigate } from '@/lib/router'
import { cn } from '@/lib/utils'
import { itemName, STAGE_ICON } from './stages'

// The path to ready as a winding map (after Scott's, 2026-10-23, in our look): each stage opens
// with a header that sticks while you scroll through it, its checklist as round steps snaking down
// the page, and a trophy closing it. The step to do next (the AI's pick, as Home's Up next) wears a
// Start bubble. Every step opens its drill: the order is a suggestion. Wide, the stage's icon sits
// large in the hollow the curve leaves on the left; narrow, it moves into the header.

// How far right of the centre line each step sits, at the path's full 700px, repeating every four
// steps (out, further, back, centre); scaled with the path's width, so a phone keeps the curve.
const BULGE = [0, 48, 80, 48]
const offset = (x: number) => `${(x / 700) * 100}cqw`
// A step's left edge: the centre line, out by its bulge, less half a step (56px)
const at = (x: number): CSSProperties => ({
  paddingLeft: `max(0px, calc(var(--center) + ${offset(x)} - 28px))`,
})

export function PathMap({
  path,
  here,
  items,
  next,
}: {
  path: Stage[]
  here: Stage | null
  items: Record<StageId, Item[]>
  // The id of the item to do next
  next?: string
}) {
  return (
    <div className="@container">
      {path.map((s, i) => (
        <PathStage
          key={s.id}
          stage={s}
          n={i + 1}
          here={s.id === here?.id}
          items={items[s.id]}
          next={next}
          fill={ICON_FILLS[i % ICON_FILLS.length]}
        />
      ))}
    </div>
  )
}

function PathStage({
  stage,
  n,
  here,
  items,
  next,
  fill,
}: {
  stage: Stage
  n: number
  here: boolean
  items: Item[]
  next?: string
  fill: string
}) {
  const Icon = STAGE_ICON[stage.id]
  return (
    <section
      id={stage.id}
      aria-labelledby={`${stage.id}-title`}
      className="scroll-mt-[calc(var(--app-nav-height,0px)+12px)] pb-12 [--center:22%] @[560px]:[--center:40%]"
      style={{ '--color-icon-fill': fill } as CSSProperties}
    >
      <header
        className={cn(
          'sticky top-[calc(var(--app-nav-height,0px)+12px)] z-10 flex items-center gap-4 rounded-xl border bg-surface px-5 py-4',
          here ? 'border-brand' : 'border-card-border',
        )}
      >
        <Icon
          size={40}
          weight="duotone"
          aria-hidden="true"
          className="icon-duotone shrink-0 text-ink-strong @[560px]:hidden"
        />
        <div className="min-w-0 flex-1">
          <p className="text-[13px] text-card-body tabular-nums">
            Stage {n} · {stage.done ? 'Done' : stage.status}
          </p>
          <h2
            id={`${stage.id}-title`}
            className="text-[18px] leading-snug font-semibold tracking-tight text-ink-strong"
          >
            {stage.name}
            {here && <span className="sr-only">, you’re here</span>}
          </h2>
          <p className="mt-0.5 text-[14px] leading-snug text-card-body">{stage.about}</p>
        </div>
        {stage.done ? (
          <span
            aria-hidden="true"
            className="flex size-8 shrink-0 items-center justify-center rounded-full bg-progress text-on-ink"
          >
            <Check className="size-4.5" strokeWidth={3} />
          </span>
        ) : (
          <Bar value={stage.fill} className="h-1.5 w-20 shrink-0 max-sm:hidden" />
        )}
      </header>
      <div className="relative mt-10">
        <BigIcon icon={Icon} />
        <ol aria-label={`${stage.name} steps`} className="flex flex-col gap-4">
          {items.map((x, j) => (
            <Step
              key={x.id}
              stage={stage.id}
              item={x}
              n={j + 1}
              x={BULGE[j % BULGE.length]}
              start={x.id === next}
            />
          ))}
          <li className="flex" style={at(BULGE[items.length % BULGE.length])}>
            <span className="flex size-14 shrink-0 items-center justify-center">
              <Trophy
                aria-hidden="true"
                className={cn('size-9', stage.done ? 'text-progress' : 'text-icon-faint')}
                fill={stage.done ? 'currentColor' : 'none'}
                fillOpacity={0.2}
                strokeWidth={1.75}
              />
            </span>
            <span className="sr-only">
              {stage.done ? `${stage.name} complete` : `${stage.name} trophy, not yet earned`}
            </span>
          </li>
        </ol>
      </div>
    </section>
  )
}

// The stage's icon, large, in the hollow left of the curve: Phosphor's duotone fill under its
// light outline, so the big icon isn't heavy. Wide paths only; narrow, it's in the header.
function BigIcon({ icon: Icon }: { icon: PhosphorIcon }) {
  return (
    <span
      aria-hidden="true"
      className="pointer-events-none absolute top-6 hidden size-[120px] -translate-x-1/2 text-ink-strong @[560px]:block"
      style={{ left: 'calc(var(--center) / 2)' }}
    >
      <Icon size={120} weight="duotone" className="icon-duotone icon-fill-only absolute inset-0" />
      <Icon size={120} weight="light" className="absolute inset-0" />
    </span>
  )
}

// One step: a round mark on the curve (a check once done, cyan for the one to do next, else its
// number) and its name to the right, wrapping as far as it needs; a set shows how far it's got, a
// question its band. The whole row opens it.
function Step({
  stage,
  item,
  n,
  x,
  start,
}: {
  stage: StageId
  item: Item
  n: number
  x: number
  // The step to do next, under the Start bubble
  start: boolean
}) {
  const name = itemName(stage, item)
  return (
    <li className={cn('flex', start && 'mt-9')} style={at(x)}>
      <button
        type="button"
        onClick={() => navigate(item.to)}
        aria-label={`${name}: ${item.detail}${item.done ? ', done' : ''}${start ? '. Start here' : ''}`}
        aria-current={start ? 'step' : undefined}
        className="group relative flex min-w-0 flex-1 items-center gap-4 rounded-xl text-left"
      >
        {start && (
          <span
            aria-hidden="true"
            className="path-bob absolute bottom-full left-7 mb-3 -translate-x-1/2 rounded-lg border border-card-border bg-surface px-2.5 py-1 text-[12.5px] font-semibold tracking-wide whitespace-nowrap text-brand uppercase shadow-sm"
          >
            Start
            <span className="absolute top-full left-1/2 -mt-[5px] size-2.5 -translate-x-1/2 rotate-45 border-r border-b border-card-border bg-surface" />
          </span>
        )}
        <span
          className={cn(
            'flex size-14 shrink-0 items-center justify-center rounded-full text-[17px] font-semibold tabular-nums transition-[translate,border-color] group-hover:-translate-y-0.5 motion-reduce:transition-none',
            item.done
              ? 'bg-progress text-on-ink'
              : start
                ? 'bg-brand text-on-ink shadow-[0_0_0_6px_var(--color-brand-soft)]'
                : 'border-2 border-card-border bg-surface text-card-body group-hover:border-card-border-hover',
          )}
        >
          {item.done ? <Check aria-hidden="true" className="size-6" strokeWidth={3} /> : n}
        </span>
        <span className="min-w-0 flex-1 py-1">
          <span className="flex items-center gap-2 text-[15px] leading-snug font-semibold break-words text-ink-strong group-hover:text-brand">
            <span className="min-w-0">{name}</span>
            {item.band && item.band !== 'none' && <ScoreDot band={item.band} />}
          </span>
          {!item.band && (
            <span className="mt-0.5 block text-[13.5px] text-card-body tabular-nums">
              {item.detail}
            </span>
          )}
        </span>
      </button>
    </li>
  )
}
