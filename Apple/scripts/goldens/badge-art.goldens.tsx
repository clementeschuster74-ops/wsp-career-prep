import { writeFileSync } from 'node:fs'
import { createElement } from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import { test, vi } from 'vitest'
import { BadgeEmblem } from '@/components/home/BadgeEmblem'
import { ROLES } from '@/data/curriculum'
import { badgesFor } from '@/data/badges'

// Every Phosphor icon becomes <i data-icon="Name">, so the render says which icon a badge draws.
vi.mock('@phosphor-icons/react', async (original) => ({
  ...(await original<object>()),
  ...Object.fromEntries(
    [
      'ArrowsClockwise', 'Bank', 'Barbell', 'Brain', 'Calculator', 'CalendarCheck', 'ChartLine',
      'ChartLineUp', 'ChatCircleDots', 'Crown', 'Diamond', 'Factory', 'Fire', 'GameController',
      'Handshake', 'Lightning', 'LockKey', 'MicrophoneStage', 'PuzzlePiece', 'Rocket', 'Scales',
      'Sparkle', 'SealCheck', 'Star', 'Table', 'Trophy', 'UserCircle',
    ].map((n) => [
      n + 'Icon',
      (p: { size: number; weight: string }) =>
        createElement('i', { 'data-icon': n, 'data-size': p.size, 'data-weight': p.weight }),
    ]),
  ),
}))

// What the web's BadgeEmblem draws for every badge of every role, earned and not: its outline path,
// the frame gradient's four colors, the sparkles, the icon, its size and weight and where it sits.
// Read out of the rendered markup. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/badge-art.vitest.config.ts
const KINDS = ['first', 'level', 'category', 'nailed', 'learning', 'streak', 'mock', 'game'] as const
const attr = (s: string, name: string) => s.match(new RegExp(`${name}="([^"]*)"`))?.[1]

function describe(id: string, kind: (typeof KINDS)[number], earned: boolean) {
  const html = renderToStaticMarkup(<BadgeEmblem id={id} kind={kind} earned={earned} size={100} />)
  const paths = [...html.matchAll(/<path [^>]*>/g)].map((m) => m[0])
  const body = paths.find((p) => /stroke-width="(7|4)"/.test(p))!
  const icon = html.match(/<i [^>]*>/)![0]
  return {
    id,
    kind,
    earned,
    outline: attr(body, 'd'),
    strokeWidth: attr(body, 'stroke-width'),
    frame: earned ? [...html.matchAll(/<stop offset="([\d.]+)" stop-color="(#\w+)"/g)].slice(0, 4).map((m) => [m[1], m[2]]) : [],
    sparkles: paths.filter((p) => /fill="#(e6ebef|ffe78a)"/.test(p)).map((p) => [attr(p, 'fill'), attr(p, 'opacity') ?? '1']),
    ribbon: html.includes('M34 0 L48 0'),
    icon: attr(icon, 'data-icon'),
    iconSize: attr(icon, 'data-size'),
    iconWeight: attr(icon, 'data-weight'),
    iconTop: attr(html.match(/<span class="[^"]*"[^>]*style="top:[^"]*"/)![0], 'style'),
  }
}

test('writes the badge art goldens', () => {
  const badges = new Map<string, (typeof KINDS)[number]>()
  for (const role of ROLES) for (const b of badgesFor(role)) badges.set(b.id, b.kind)
  // One id per kind that has no icon of its own, so BY_KIND is exercised
  for (const k of KINDS) badges.set(`unmapped-${k}`, k)
  const rows = [...badges].flatMap(([id, kind]) => [describe(id, kind, true), describe(id, kind, false)])
  writeFileSync('Apple/scripts/goldens/badge-art.json', JSON.stringify(rows) + '\n')
})
