import { BookOpenUserIcon, ChatsCircleIcon, type Icon as PhosphorIcon } from '@phosphor-icons/react'
import { Check, Star, Trophy } from 'lucide-react'
import type { CSSProperties } from 'react'
import dealYouveFollowed from '@/assets/path/deal-youve-followed.png'
import deferredTaxLiability from '@/assets/path/deferred-tax-liability.png'
import evEbitdaVsPe from '@/assets/path/ev-ebitda-vs-pe.png'
import financialAnalysis from '@/assets/path/financial-analysis.png'
import footballField from '@/assets/path/football-field.png'
import profitableBankruptcy from '@/assets/path/profitable-bankruptcy.png'
import stockVsCash from '@/assets/path/stock-vs-cash.png'
import yourStory from '@/assets/path/your-story.png'
import { WeakIcon } from '@/components/questions/MetaIcons'
import type { Item, Stage, StageId } from '@/data/path'
import { navigate } from '@/lib/router'
import { cn } from '@/lib/utils'
import { itemName } from './stages'

// The path to ready as a winding map: Scott's Duolingo-style path (2026-10-23), copied. Each stage
// opens with a banner that sticks while you scroll through it, its checklist as round, pressable
// steps snaking down the page, and a trophy closing it. The step to do next (the AI's pick, as
// Home's next step) is blue under a bobbing Start bubble. Every step opens its drill: the order is a
// suggestion. In the hollows the curve leaves on the left, Scott's pictures ask an example question.
// Names wrap as far as they need, never cut (our rule; Scott clamped them to two lines). His art
// had white backgrounds, cleared to transparent so it sits on the page in light and dark.

// Each stage's pictures and what they say (Scott's): beside the 3rd step, the 7th, the 11th and so on
// (the furthest right of each bulge), in order, as far as the stage goes; `node` (1-based) pins one
// to a later bend. A stage without a picture shows its icon alone.
type Art = { img?: string; icon?: PhosphorIcon; say?: string; node?: number }
const STAGE_ART: Record<StageId, Art[]> = {
  story: [{ img: yourStory, say: 'Walk me through your resume.' }],
  core: [
    { img: financialAnalysis, say: 'What is EBITDA, and why is it so widely used?' },
    { img: evEbitdaVsPe, say: 'Why is EV/EBITDA used more often than P/E?' },
    { img: stockVsCash, say: 'Why would an acquirer pay with stock instead of cash?' },
    { img: dealYouveFollowed, say: 'Tell me about a deal you’ve followed.' },
  ],
  depth: [
    { img: profitableBankruptcy, say: 'How can a profitable company go bankrupt?', node: 3 },
    { img: deferredTaxLiability, say: 'What is a deferred tax liability?', node: 7 },
    { img: footballField, say: 'What is a football field chart?', node: 11 },
  ],
  stories: [{ icon: BookOpenUserIcon }],
  mocks: [{ icon: ChatsCircleIcon }],
}

// How far each step sits right of the centre line, at the path's full 700px, repeating every four
// steps: a bulge to the right and back. Scaled with the path's width (container units), so a phone
// keeps the curve. The centre line (--center) sits a little left of the middle, further left on a
// phone, where the names need the room.
const BULGE = [0, 48, 80, 48]
const BEND = BULGE.indexOf(Math.max(...BULGE))
const offset = (x: number) => `${(x / 700) * 100}cqw`

type Look = 'done' | 'next' | 'open'
// Each look's face, the darker lip under it (the 3D press) and its icon's color
const FACE: Record<Look, { face: string; lip: string; icon: string }> = {
  done: { face: 'var(--color-path-done)', lip: 'var(--color-path-done-lip)', icon: '#0f1318' },
  next: { face: 'var(--color-path-next)', lip: 'var(--color-path-next-lip)', icon: '#ffffff' },
  open: {
    face: 'var(--color-path-open)',
    lip: 'var(--color-path-open-lip)',
    icon: 'var(--color-path-open-icon)',
  },
}

export function PathMap({
  path,
  here,
  items,
  next,
}: {
  path: Stage[]
  here: Stage | null
  items: Record<StageId, Item[]>
  // The id of the step to do next
  next?: string
}) {
  return (
    <div className="@container mx-auto w-full max-w-[700px]">
      {path.map((s, i) => {
        const list = items[s.id]
        const nextIndex = list.findIndex((x) => x.id === next)
        // The bends: the 3rd step, the 7th, the 11th... (a short stage, its middle)
        const bends = list.map((_, j) => j).filter((j) => j % BULGE.length === BEND)
        if (!bends.length) bends.push(Math.floor(list.length / 2))
        const art = new Map<number, Art>()
        STAGE_ART[s.id].forEach((a, k) => {
          const row = a.node ? bends.find((j) => j === a.node! - 1) : bends[k]
          // Past the stage's last bend there's no room for it
          if (row !== undefined) art.set(row, a)
        })
        return (
          <section
            key={s.id}
            id={s.id}
            aria-labelledby={`${s.id}-title`}
            className="relative scroll-mt-[calc(var(--app-nav-height,0px)+12px)] pb-14 [--center:38cqw] @[520px]:[--center:46cqw]"
            style={
              {
                '--color-icon-fill': i % 2 ? 'var(--color-path-next)' : 'var(--color-path-done)',
              } as CSSProperties
            }
          >
            <Banner stage={s} n={i + 1} here={s.id === here?.id} />
            <ol aria-label={`${s.name} steps`} className="mt-14 flex flex-col gap-5">
              {list.map((x, j) => (
                <Node
                  key={x.id}
                  stage={s.id}
                  item={x}
                  x={BULGE[j % BULGE.length]}
                  look={x.done ? 'done' : j === nextIndex ? 'next' : 'open'}
                  art={art.get(j)}
                />
              ))}
              <TrophyNode stage={s} x={BULGE[list.length % BULGE.length]} />
            </ol>
          </section>
        )
      })}
    </div>
  )
}

// A stage's banner: sticks to the top (under the phone's bar) while you're in its stretch of the
// path. Every stage in Scott's blue-to-lime gradient (lime kept to the corner, so white text reads
// everywhere else), with a check once it's done. Its name and pass bar sit at the left; how far
// along it is stands at the right as a thin meter and a bare count, with a triangle and number when
// some are Shaky. The words for all of it are for screen readers.
function Banner({ stage, n, here }: { stage: Stage; n: number; here: boolean }) {
  return (
    <div className="sticky top-[calc(var(--app-nav-height,0px)+12px)] z-10 flex items-center gap-4 rounded-xl bg-[linear-gradient(45deg,var(--color-path-banner)_90%,var(--color-path-done))] px-5 py-4 text-white [text-shadow:0_1px_2px_rgb(0_0_0/0.18)]">
      <div className="min-w-0 flex-1">
        <h2 id={`${stage.id}-title`} className="text-[19px] leading-snug font-bold">
          {stage.name}
          {here && <span className="sr-only">, you’re here</span>}
        </h2>
        {stage.about && (
          <p className="mt-0.5 text-[14px] leading-snug text-white/90">{stage.about}</p>
        )}
        <p className="sr-only">
          Stage {n}: {stage.status}
          {stage.done && ', done'}
        </p>
      </div>
      <div
        aria-hidden="true"
        className="flex shrink-0 items-center gap-2.5 text-[13px] font-bold tabular-nums"
      >
        {stage.shaky > 0 && (
          <span className="flex items-center gap-1">
            <WeakIcon className="size-4" strokeWidth={2.25} />
            {stage.shaky}
          </span>
        )}
        <span className="h-1.5 w-20 overflow-hidden rounded-full bg-white/30 @max-[420px]:w-12">
          <span
            className="block h-full rounded-full bg-white"
            style={{ width: `${100 * stage.fill}%` }}
          />
        </span>
        {stage.have}/{stage.total}
      </div>
      {/* The check's place stays (on all but the narrowest banners), so the count never moves onto
          the lime corner, where white can't be read. */}
      <span
        aria-hidden="true"
        className={cn(
          'flex size-9 shrink-0 items-center justify-center rounded-full',
          !stage.done && '@max-[420px]:hidden',
        )}
        style={stage.done ? { background: FACE.done.face, color: FACE.done.icon } : undefined}
      >
        {stage.done && <Check className="size-5" strokeWidth={3} />}
      </span>
    </div>
  )
}

// One step: a round, pressable button on the curve (a check once done, else a star) with its name
// to the right, filling the room to the path's edge; the name is part of the button, so it opens
// the step too. The map says "Accounting"; its full name ("Core Accounting") is the button's label.
// A bend can carry a picture in the hollow on the left.
function Node({
  stage,
  item,
  x,
  look,
  art,
}: {
  stage: StageId
  item: Item
  x: number
  look: Look
  art?: Art
}) {
  const f = FACE[look]
  const name = itemName(stage, item)
  const Icon = look === 'done' ? Check : Star
  const start = look === 'next'
  return (
    <li className={cn('relative h-[74px] w-full', start && 'mt-6')}>
      {art && <Picture art={art} />}
      <button
        type="button"
        onClick={() => navigate(item.to)}
        aria-label={`${name}: ${item.detail}${item.done ? ', done' : ''}${start ? '. Start here' : ''}`}
        aria-current={start ? 'step' : undefined}
        title={item.task}
        className="group absolute top-0 size-[68px] rounded-full"
        style={{ left: `calc(var(--center) + ${offset(x)} - 34px)` }}
      >
        {start && (
          <span
            aria-hidden="true"
            className="path-bob absolute bottom-full left-1/2 z-[1] mb-3 -translate-x-1/2 rounded-lg border-2 border-card-border bg-surface px-3 py-1.5 text-[12.5px] font-bold tracking-wide whitespace-nowrap text-brand uppercase"
          >
            Start
            <span className="absolute top-full left-1/2 -mt-[5px] size-2.5 -translate-x-1/2 rotate-45 border-r-2 border-b-2 border-card-border bg-surface" />
          </span>
        )}
        <span
          className={cn(
            'flex size-full items-center justify-center rounded-full shadow-[0_6px_0_var(--lip)] transition-[translate,box-shadow,filter] duration-75 group-hover:brightness-105 group-active:translate-y-[5px] group-active:shadow-[0_1px_0_var(--lip)] motion-reduce:transition-none',
            start &&
              'ring-4 ring-[color-mix(in_srgb,var(--color-path-next)_20%,transparent)] ring-offset-4 ring-offset-page',
          )}
          style={{ background: f.face, color: f.icon, '--lip': f.lip } as CSSProperties}
        >
          <Icon
            aria-hidden="true"
            className="size-7"
            strokeWidth={look === 'done' ? 3.5 : 2}
            fill={look === 'done' ? 'none' : 'currentColor'}
          />
        </span>
        {/* The name, on the right: from the step (34px out, then 16px) to the path's edge */}
        <span
          className="absolute top-1/2 left-[calc(100%+16px)] -translate-y-1/2 text-left text-[15px] leading-snug font-semibold text-ink-strong group-hover:text-brand"
          style={{ width: `calc(100cqw - var(--center) - ${offset(x)} - 50px)` }}
        >
          {item.title}
        </span>
      </button>
    </li>
  )
}

// The stage's end: a trophy, lime once the stage is done.
function TrophyNode({ stage, x }: { stage: Stage; x: number }) {
  const f = FACE[stage.done ? 'done' : 'open']
  return (
    <li className="relative mt-2 h-[87px] w-full">
      <span
        aria-hidden="true"
        className="absolute top-0 flex size-[80px] items-center justify-center rounded-full"
        style={{
          left: `calc(var(--center) + ${offset(x)} - 40px)`,
          background: f.face,
          color: f.icon,
          boxShadow: `0 7px 0 ${f.lip}`,
        }}
      >
        <Trophy className="size-9" strokeWidth={2} />
      </span>
      <span className="sr-only">
        {stage.done ? `${stage.name} complete` : `${stage.name} trophy, not yet earned`}
      </span>
    </li>
  )
}

// A picture in a bend's hollow, saying its example question in a speech bubble (a picture without
// one is the icon alone), the two centred on the bend. The bubble goes on a phone, where the
// picture shrinks.
function Picture({ art }: { art: Art }) {
  return (
    <div
      aria-hidden="true"
      className="pointer-events-none absolute top-1/2 flex w-[240px] -translate-x-1/2 -translate-y-1/2 flex-col items-center gap-3 @max-[520px]:w-auto"
      style={{ left: 'calc(var(--center) * 0.52)' }}
    >
      {art.say && (
        <p className="relative w-[200px] rounded-lg border-2 border-card-border bg-surface px-4 py-3 text-[14px] leading-snug text-card-body @max-[520px]:hidden">
          {art.say}
          {/* The bubble's tail, toward the picture */}
          <span className="absolute top-full left-8 -mt-[5px] size-2.5 rotate-45 border-r-2 border-b-2 border-card-border bg-surface" />
        </p>
      )}
      {art.img ? (
        <img
          src={art.img}
          alt=""
          className="max-h-[125px] w-auto max-w-[200px] @max-[520px]:max-w-[88px]"
        />
      ) : (
        art.icon && <LightDuotone icon={art.icon} />
      )}
    </div>
  )
}

// A big duotone icon with a lighter outline (Scott's): the duotone's fill (in --color-icon-fill,
// outline hidden) under the light-weight outline of the same icon, drawn on the same grid.
function LightDuotone({ icon: Icon }: { icon: PhosphorIcon }) {
  return (
    <span className="relative inline-flex size-[120px] shrink-0 text-ink-strong @max-[520px]:size-[72px]">
      <Icon weight="duotone" className="icon-duotone icon-fill-only absolute inset-0 size-full" />
      <Icon weight="light" className="absolute inset-0 size-full" />
    </span>
  )
}
