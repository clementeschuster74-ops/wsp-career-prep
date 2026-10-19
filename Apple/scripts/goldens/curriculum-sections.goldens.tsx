import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { act, cleanup, fireEvent, render } from '@testing-library/react'
import { test } from 'vitest'
import { CurriculumSections, SessionSearchResults } from '@/components/home/CurriculumSections'
import { CHAPTERS, CURRICULA, type Chapter, type LessonStatus } from '@/data/curriculum'
import { currentProgress, recordSessionConcept, resetProgress, saveConversation } from '@/data/progress'
import { syllabusFor } from '@/data/syllabus'

// Real output of src/components/home/CurriculumSections.tsx for the native parity test
// (Apple/Tests/CurriculumSectionsTests.swift): what the topic library (CurriculumSections) and the
// search results (SessionSearchResults) show, in order, for every topic, Status filter and a set of
// queries over the bundled curriculum, with sessions in progress and complete. Never edit the JSON
// by hand:
//   npx vitest run --config Apple/scripts/goldens/curriculum-sections.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

type Block =
  | { kind: 'text'; text: string }
  | { kind: 'topic'; name: string }
  | {
      kind: 'section'
      id: string
      title: string
      aside: string
      fill: string
      lessons: { id: string; title: string; status: string | null }[]
    }

// The rendered page in document order: plain lines (empty states, "No matches in…", "Also in other
// topics"), other topics' headings, and each section with its cards (the id each card opens).
function read(container: HTMLElement, opened: string[]): Block[] {
  const nodes = container.querySelectorAll<HTMLElement>(
    'p, section[aria-label] > h2, section[aria-labelledby]',
  )
  return [...nodes].map((node): Block => {
    if (node.tagName === 'P') return { kind: 'text', text: node.textContent! }
    if (node.tagName === 'H2') return { kind: 'topic', name: node.textContent! }
    const header = node.querySelector('h2')!
    const lessons = [...node.querySelectorAll<HTMLButtonElement>('button')].map((button) => {
      opened.length = 0
      fireEvent.click(button)
      return {
        id: opened[0],
        title: button.querySelector('span.flex-col > span')!.textContent!,
        status: button.querySelector('[role="img"]')?.getAttribute('aria-label') ?? null,
      }
    })
    return {
      kind: 'section',
      id: node.getAttribute('aria-labelledby')!.replace(/-title$/, ''),
      title: header.textContent!,
      aside: header.nextElementSibling?.textContent ?? '',
      fill: node.style.getPropertyValue('--color-icon-fill'),
      lessons,
    }
  })
}

test('curriculum sections goldens', () => {
  // Progress: every fifth session has a concept checked or a conversation (in progress), and
  // another every fifth has its whole syllabus understood (complete).
  act(() => resetProgress())
  const lessons = CHAPTERS.flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons))
  act(() => {
    lessons.forEach((l, i) => {
      const items = syllabusFor(l.id)
      if (!items.length) return
      if (i % 5 === 1) recordSessionConcept(l.id, items[0].id, 'shaky')
      if (i % 5 === 2) items.forEach((x) => recordSessionConcept(l.id, x.id, 'understood'))
      if (i % 5 === 3 && items.length > 1) recordSessionConcept(l.id, items[0].id, 'understood')
      if (i % 5 === 4 && i % 10 === 4)
        saveConversation({
          id: `c-${l.id}`,
          lessonId: l.id,
          startedAt: 1,
          origin: { kind: 'session' },
          messages: [{ from: 'coach', text: 'Hi' }],
          current: items[0].id,
          covered: [],
        })
    })
  })
  const progress = currentProgress()

  const statuses: (LessonStatus | null)[] = [null, 'in-progress', 'not-started', 'complete']
  const opened: string[] = []
  const onOpen = (id: string) => opened.push(id)

  // The topic library under the seeded progress, then under none (every filter but Not started
  // then shows the empty state).
  const libraryWith = (progressName: 'seeded' | 'empty') =>
    CHAPTERS.flatMap((topic) =>
      statuses.map((status) => {
        const { container } = render(
          <CurriculumSections curriculum={CURRICULA[topic]} status={status} onOpen={onOpen} />,
        )
        const blocks = read(container, opened)
        cleanup()
        return { progress: progressName, topic, status, blocks }
      }),
    )
  const library = libraryWith('seeded')

  const intro = lessons[7].intro
  const queries = [
    'cash',
    'Cash Flows',
    '  VALUATION  ',
    'debt',
    'interest',
    'merger',
    'EBITDA',
    'ETFs',
    'the',
    'zzzznotfound',
    '   ',
    ...CHAPTERS.map((c) => CURRICULA[c][0].title),
    CURRICULA['M&A'][1].title.toUpperCase(),
    intro.slice(3, 20),
    lessons[30].title,
  ]
  const search = (CHAPTERS as readonly Chapter[]).flatMap((current) =>
    queries.flatMap((query) =>
      statuses.map((status) => {
        const { container } = render(
          <SessionSearchResults current={current} query={query} status={status} onOpen={onOpen} />,
        )
        const blocks = read(container, opened)
        cleanup()
        return { current, query, status, blocks }
      }),
    ),
  )
  act(() => resetProgress())
  library.push(...libraryWith('empty'))
  out('curriculum-sections.json', { progress, library, search })
}, 600_000)
