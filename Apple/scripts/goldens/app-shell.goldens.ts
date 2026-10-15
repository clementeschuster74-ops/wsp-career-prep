import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
import { CHAPTERS, CURRICULA } from '@/data/curriculum'
import { PAGES } from '@/data/nav'
import { SESSION_STATUSES } from '@/data/sessionStatus'

// Real values App.tsx shows for the native shell and study library (Apple/Tests/AppShellTests.swift):
// the topic tabs in order with App.tsx's count (`CURRICULA[c].reduce((n, sec) => n +
// sec.lessons.length, 0)`), the Status filter's options, and the destinations in the sidebar's
// order. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/app-shell.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

test('app shell goldens', () => {
  out('app-shell.json', {
    topics: CHAPTERS.map((c) => ({
      name: c,
      count: CURRICULA[c].reduce((n, sec) => n + sec.lessons.length, 0),
    })),
    statuses: SESSION_STATUSES.map((f) => ({ id: f.id, label: f.label })),
    pages: PAGES.map((p) => ({ id: p.id, label: p.label })),
  })
})
