import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { cleanup, render } from '@testing-library/react'
import { createElement } from 'react'
import { test } from 'vitest'
import { CURRICULA } from '@/data/curriculum'
import type { Conversation } from '@/data/progress'
import { syllabusWithGoals } from '@/data/goals'
import { syllabusFor, type SessionStatus, type SyllabusItem } from '@/data/syllabus'
import { SessionRail, SessionSheetButton } from '@/components/session/SessionRail'

// What src/components/session/SessionRail.tsx actually shows, for the native parity test: the
// summary line, each concept's mark, highlight, goal and shaky note, the footer's started line,
// its conversation rows and whether New conversation is offered, and the sheet button's text.
// Real sessions' syllabi; concept standings and conversations are test inputs. Times sit at noon
// UTC so the dates read the same in any time zone the generator runs in. Never edit the JSON:
//   npx vitest run --config Apple/scripts/goldens/session-rail.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

const DAY = 24 * 60 * 60 * 1000
const NOON = Date.UTC(2026, 0, 3, 12)
const convo = (i: number, messages: number): Conversation => ({
  id: `c${i}`,
  lessonId: 'x',
  startedAt: NOON + i * 40 * DAY,
  updatedAt: NOON + i * 40 * DAY + 3 * DAY,
  origin: { kind: 'session' },
  messages: Array.from({ length: messages }, (_, k) => ({
    from: k % 2 ? 'student' : 'coach',
    text: 'x',
  })),
  current: null,
  covered: [],
})

const statuses = (syllabus: SyllabusItem[]): Record<string, Record<string, SessionStatus>> => ({
  none: {},
  first: syllabus[0] ? { [syllabus[0].id]: 'understood' } : {},
  mixed: Object.fromEntries(
    syllabus.flatMap((x, i) =>
      i % 3 === 2 ? [] : [[x.id, i % 3 === 0 ? 'understood' : 'shaky'] as const],
    ),
  ),
  all: Object.fromEntries(syllabus.map((x) => [x.id, 'understood'] as const)),
  shaky: Object.fromEntries(syllabus.map((x) => [x.id, 'shaky'] as const)),
})

const text = (el: Element | null | undefined) => el?.textContent ?? null

test('session rail goldens', () => {
  const lessons = Object.values(CURRICULA)
    .flatMap((sections) => sections.flatMap((s) => s.lessons.map((l) => l.id)))
    .filter((id) => syllabusFor(id).length > 0)
    .filter((_, i) => i % 20 === 0)
  const histories: [Conversation[], string][] = [
    [[], 'new'],
    [[convo(0, 1)], 'c0'],
    [[convo(2, 5), convo(1, 2), convo(0, 1)], 'c1'],
  ]
  const cases = []
  for (const lessonId of lessons) {
    const syllabus = syllabusWithGoals(lessonId)
    for (const [name, status] of Object.entries(statuses(syllabus))) {
      const currents = [null, syllabus[0].id, syllabus[syllabus.length - 1].id, 'done']
      for (const [ci, current] of currents.entries()) {
        const [conversations, open] = histories[(ci + name.length) % histories.length]
        for (const offerNew of [false, true]) {
          const props = {
            syllabus,
            status,
            current,
            conversations,
            open,
            onOpenConversation: () => {},
            onNewConversation: offerNew ? () => {} : undefined,
          }
          const rail = render(createElement(SessionRail, props)).container
          const items = [...rail.querySelectorAll('ol > li')].map((li) => {
            const lines = [...li.querySelectorAll(':scope > span > span')].map((s) => s.textContent)
            return {
              mark: li.querySelector('svg')?.getAttribute('aria-label'),
              now: li.getAttribute('aria-current') === 'step',
              lines,
            }
          })
          const footer = [...rail.querySelectorAll('p')].find((p) =>
            p.textContent?.startsWith('Started'),
          )
          const rows = [...rail.querySelectorAll('ul button')].map((b) => ({
            date: text(b.children[0]),
            detail: text(b.children[1]),
            open: b.getAttribute('aria-current') === 'true',
          }))
          const hasNew = [...rail.querySelectorAll('button')].some(
            (b) => b.textContent === 'New conversation',
          )
          const summary = text(rail.querySelector('h2 + p'))
          cleanup()
          const button = render(createElement(SessionSheetButton, props)).container
          const concept = text(button.querySelector('.study-sheet-button'))
          cleanup()
          cases.push({
            lessonId,
            status,
            current,
            conversations: conversations.map((c) => ({
              id: c.id,
              startedAt: c.startedAt,
              updatedAt: c.updatedAt,
              messages: c.messages.length,
            })),
            open,
            offerNew,
            summary,
            items,
            started: text(footer),
            rows,
            hasNew,
            concept,
          })
        }
      }
    }
  }
  out('session-rail.json', { cases })
}, 120_000)
