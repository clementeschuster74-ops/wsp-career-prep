import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { test } from 'vitest'
import { QuestionPopover } from '@/components/session/QuestionPicker'
import { CHAPTERS, CURRICULA } from '@/data/curriculum'
import { DIFFICULTIES, TOPIC_QUESTIONS } from '@/data/questions'

// Real output of src/components/session/QuestionPicker.tsx's chooser for the native parity test
// (Apple/Tests/QuestionPickerTests.swift): for a study session or the whole bank, a search and a
// topic and difficulty, the live count line, the numbers of the rows shown (at most 50, never the
// answer) and the empty message. Rendered through QuestionPopover, which shares the chooser with
// the dialog. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/question-picker.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

type Case = { lessonId?: string; query?: string; topic?: string; difficulty?: string }

const all = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
const lessons = CHAPTERS.flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons.map((l) => l.id)))
const has = (id: string) => all.some((x) => x.lesson === id || x.lessons?.includes(id))
const withQuestions = lessons.filter(has)
// A lesson whose questions are also listed under another (`lessons`), and one with none, if any.
const shared = lessons.find((id) => all.some((x) => x.lesson !== id && x.lessons?.includes(id)))
const without = lessons.find((id) => !has(id))
// The session with the fewest questions (one, if any has one), and each topic's last number, which
// no longer number contains, so it finds that question alone.
const count = (id: string) => all.filter((x) => x.lesson === id || x.lessons?.includes(id)).length
const fewest = withQuestions.reduce((a, b) => (count(b) < count(a) ? b : a))
const lastNumbers = CHAPTERS.map((c) => TOPIC_QUESTIONS[c][TOPIC_QUESTIONS[c].length - 1].number)
// A topic and difficulty with no questions, if the bank has one.
const emptyPair = CHAPTERS.flatMap((t) => DIFFICULTIES.map((d) => [t, d.id] as const)).find(
  ([t, d]) => !TOPIC_QUESTIONS[t].some((x) => x.difficulty === d),
)

const cases: Case[] = [
  {},
  { lessonId: withQuestions[0] },
  { lessonId: withQuestions[withQuestions.length - 1] },
  ...(shared ? [{ lessonId: shared }] : []),
  ...(without ? [{ lessonId: without }] : []),
  { lessonId: fewest },
  // No real session lacks bank questions, so this id stands for one: the "Search to find a
  // question" line, and its search still reaching the whole bank.
  { lessonId: 'no-such-lesson' },
  { lessonId: 'no-such-lesson', query: 'wacc' },
  { lessonId: withQuestions[0], query: '   ' },
  { lessonId: withQuestions[0], query: 'ebitda' },
  { lessonId: withQuestions[0], topic: 'Valuation' },
  { lessonId: withQuestions[0], difficulty: 'hard' },
  { query: 'wacc' },
  { query: '  EBITDA  ' },
  { query: 'swaps' },
  { query: 'Équity' },
  { query: 'ACC-12' },
  { query: 'zzqx' },
  { query: 'zzqx', topic: 'Accounting', difficulty: 'easy' },
  { topic: 'Accounting' },
  { difficulty: 'hard' },
  { topic: CHAPTERS[CHAPTERS.length - 1], difficulty: 'medium' },
  { topic: 'Valuation', query: 'terminal value' },
  ...(emptyPair ? [{ topic: emptyPair[0], difficulty: emptyPair[1] }] : []),
  ...CHAPTERS.map((topic) => ({ topic })),
  ...lastNumbers.map((query) => ({ query })),
  ...DIFFICULTIES.map((d) => ({ difficulty: d.id })),
]

test('question picker goldens', () => {
  const results = cases.map((c) => {
    render(
      <div>
        <QuestionPopover lessonId={c.lessonId} onClose={() => {}} />
      </div>,
    )
    if (c.query !== undefined)
      fireEvent.change(screen.getByRole('searchbox'), { target: { value: c.query } })
    if (c.topic !== undefined)
      fireEvent.change(screen.getByLabelText('Topic'), { target: { value: c.topic } })
    if (c.difficulty !== undefined)
      fireEvent.change(screen.getByLabelText('Difficulty'), { target: { value: c.difficulty } })
    const status = screen.getByRole('status').textContent
    const list = screen.getByRole('list')
    const numbers = [...list.querySelectorAll('li > button')].map(
      (b) => b.querySelector('span > span')!.textContent,
    )
    const empty = [...list.querySelectorAll('li:not(:has(button))')].map((li) => li.textContent)
    cleanup()
    return { ...c, status, numbers, empty: empty[0] ?? null }
  })
  out('question-picker.json', {
    total: all.length,
    emptyPair: emptyPair ?? null,
    without: without ?? null,
    fewest,
    cases: results,
  })
})
