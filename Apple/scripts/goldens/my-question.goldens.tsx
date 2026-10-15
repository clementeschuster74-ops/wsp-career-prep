import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { cleanup, render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { test } from 'vitest'
import { MyQuestionDialog } from '@/components/questions/MyQuestionDialog'
import { CHAPTERS } from '@/data/curriculum'
import { resetProgress, saveMine, type MyQuestion } from '@/data/progress'

// Real outputs of src/components/questions/MyQuestionDialog.tsx for the native sheet's parity
// test: each case pastes its fields into the rendered dialog, presses Add question, and records
// the key points as the field then shows them (one line per bullet, bullet removed), the errors
// under each field, the field focused, and the record saved. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/my-question.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data, null, 1) + '\n')

type Case = { q: string; a: string; points: string; difficulty?: string; topic?: string }
const long = (n: number, c = 'x') => c.repeat(n)
const cases: Case[] = [
  { q: '', a: '', points: '' },
  { q: 'Walk me through a DCF for a bank', a: '', points: '' },
  { q: '   ', a: 'An answer', points: '' },
  { q: 'Q', a: '  \n ', points: 'Only point' },
  { q: 'Q', a: 'A', points: 'one\ntwo\nthree\nfour\nfive\nsix' },
  { q: 'Q', a: 'A', points: `fine\n${long(201)}` },
  { q: 'Q', a: 'A', points: `fine\n${long(200)}` },
  { q: '', a: 'A', points: `a\nb\nc\nd\ne\n${long(250)}` },
  { q: 'Q', a: 'A', points: '- Payout ratio\n* ROE\n•Dividends\n  •  Cost of equity \n-5% growth' },
  { q: 'Q', a: 'A', points: 'a\n\n\nb' },
  { q: 'Q', a: 'A', points: 'first\r\nsecond\r\nthird' },
  { q: 'Q', a: 'A', points: 'Cost - equity\n**bold**\n--- rule' },
  { q: 'Q', a: 'A', points: 'one\n\n\n\n\n\ntwo\nthree\nfour\nfive' },
  { q: long(600, 'q'), a: long(9000, 'a'), points: '' },
  { q: ' Value a bank ', a: ' Use a DDM. ', points: 'Dividends', difficulty: 'hard', topic: 'Valuation' },
  { q: 'Why banks?', a: 'Because.', points: '', difficulty: 'easy', topic: '' },
]

test('MyQuestionDialog goldens', async () => {
  const results = []
  for (const c of cases) {
    resetProgress()
    localStorage.clear()
    const user = userEvent.setup()
    render(<MyQuestionDialog onClose={() => {}} />)
    const field = (label: RegExp) => screen.getByLabelText(label) as HTMLTextAreaElement
    for (const [label, text] of [
      [/^Question/, c.q],
      [/^Answer/, c.a],
    ] as const) {
      if (!text) continue
      await user.click(field(label))
      await user.paste(text)
    }
    if (c.points) {
      await user.click(field(/^Key points/))
      await user.paste(c.points)
    }
    if (c.difficulty) await user.selectOptions(screen.getByLabelText('Difficulty'), c.difficulty)
    if (c.topic !== undefined) await user.selectOptions(screen.getByLabelText(/^Topic/), c.topic)
    const lines = field(/^Key points/).value.split('\n').map((l) => l.replace(/^• /, ''))
    await user.click(screen.getByRole('button', { name: 'Add question' }))
    const errorOf = (key: string) =>
      document.querySelector(`[id$="-${key}-error"]`)?.textContent ?? null
    const focused = (document.activeElement?.id.match(/-(q|a|points)$/) ?? [])[1] ?? null
    const saved: MyQuestion | undefined = JSON.parse(
      localStorage.getItem('question-progress') ?? '{"mine":{}}',
    ).mine?.['my-1']
    results.push({
      ...c,
      qValue: field(/^Question/)?.value ?? null,
      aLength: field(/^Answer/)?.value.length ?? null,
      lines,
      errors: { q: errorOf('q'), a: errorOf('a'), points: errorOf('points') },
      focused,
      saved: saved
        ? { q: saved.q, a: saved.a, keyPoints: saved.keyPoints, difficulty: saved.difficulty, topic: saved.topic ?? null, number: saved.number }
        : null,
    })
    cleanup()
  }
  // Editing: saved points come back one per bullet, and an edit keeps its number.
  resetProgress()
  const mine = await saveMine({ q: 'Edit me', a: 'A', keyPoints: ['Dividends', 'Cost of equity'], difficulty: 'medium' })
  render(<MyQuestionDialog question={mine} onClose={() => {}} />)
  const edit = {
    title: screen.getByRole('dialog').getAttribute('aria-label'),
    points: (screen.getByLabelText(/^Key points/) as HTMLTextAreaElement).value,
    submit: screen.getAllByRole('button').map((b) => b.textContent).filter(Boolean),
  }
  cleanup()
  out('myQuestion.json', { chapters: CHAPTERS, cases: results, edit })
})
