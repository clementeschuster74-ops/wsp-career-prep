import { writeFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { renderToStaticMarkup } from 'react-dom/server'
import { test } from 'vitest'
import {
  DifficultyIcon,
  QuestionMeta,
  ScoreDot,
  TAG_UI,
  TagIcon,
  TierIcon,
} from '@/components/questions/MetaIcons'
import { CHAPTERS, ROLES } from '@/data/curriculum'
import { DIFFICULTIES, LIST_TIERS, SCORE_BANDS, TAGS, type Question } from '@/data/questionMeta'
import { TOPIC_QUESTIONS } from '@/data/questions'
import { tierOf } from '@/data/relevance'

// Real output of src/components/questions/MetaIcons.tsx for the native parity test
// (Apple/Tests/MetaIconsTests.swift): what the meta line shows for every bank question at real roles
// and depths, and the colors, bars and fills of the icons. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/meta-icons.vitest.config.ts
const html = (el: React.ReactElement) => {
  const div = document.createElement('div')
  div.innerHTML = renderToStaticMarkup(el)
  return div.firstElementChild!
}
// The one `text-*`, `bg-*`, `border-*` or `fill-*` token class of an element, by its CSS name.
const token = (el: Element, prefix: string) =>
  [...el.classList].find((c) => c.startsWith(prefix))?.slice(prefix.length) ?? null

test('meta icons goldens', () => {
  const own: Question = {
    id: 'my-1',
    number: 'MY-1',
    lesson: '',
    q: 'Walk me through a DCF',
    a: 'Project cash flows.',
    difficulty: 'medium',
    variants: ['How do you value a company with a DCF?'],
  }
  const all = [...CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c]), own]
  const meta = all.map((x, i) => {
    const role = ROLES[i % ROLES.length]
    // Every 11th has no tier passed (as on pages that don't rate it).
    const tier = i % 11 === 0 ? null : tierOf(role, x)
    const hideWays = i % 5 === 0
    const line = html(<QuestionMeta question={x} tier={tier ?? undefined} hideWays={hideWays} />)
    return {
      id: x.id,
      role,
      tier,
      hideWays,
      // An icon's words are its tooltip and screen-reader text; the wordings chip is plain text.
      items: [...line.children].map((c) => c.querySelector('.sr-only')?.textContent ?? c.textContent),
    }
  })
  const levels = Object.fromEntries(
    DIFFICULTIES.map(({ id }) => {
      const svg = html(<DifficultyIcon level={id} />)
      return [
        id,
        {
          color: token(svg, 'text-'),
          opacities: [...svg.querySelectorAll('rect')].map((r) => Number(r.getAttribute('opacity'))),
        },
      ]
    }),
  )
  const tiers = Object.fromEntries(
    LIST_TIERS.map(({ id }) => {
      const svg = html(<TierIcon tier={id} />)
      return [id, { color: token(svg, 'text-'), icon: token(svg, 'lucide-') }]
    }),
  )
  const dots = Object.fromEntries(
    SCORE_BANDS.map(({ id }) => {
      const dot = html(<ScoreDot band={id} />)
      return [id, { color: token(dot, 'text-'), dashed: !!dot.querySelector('circle')?.getAttribute('stroke-dasharray') }]
    }),
  )
  const tags = Object.fromEntries(
    TAGS.map(({ id }) => {
      const { mark, filled, hint } = TAG_UI[id]
      const fills = [false, true].map((on) =>
        html(<TagIcon tag={id} on={on} />).classList.contains('fill-current'),
      )
      return [id, { mark, filled, hint, fills }]
    }),
  )
  writeFileSync(
    // jsdom's import.meta.url isn't a file URL, so the path is from the repo root (vitest's root).
    resolve('Apple/scripts/goldens/meta-icons.json'),
    JSON.stringify({ own, meta, levels, tiers, dots, tags }) + '\n',
  )
})
