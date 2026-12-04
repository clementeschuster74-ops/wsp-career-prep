import { expect, test } from 'vitest'
import { QUESTION_INFO, questionByNumber, wordingOf } from './questionIndex'
import { milestones } from './behavioral'
import { currentProgress } from './progress'
import { readiness } from './readiness'

// Home counts and orders questions without their wording, which is most of the list's bytes: this
// file never imports data/questionText (or anything that does), as Home's own files don't.
test('the questions Home reads carry no wording, except the behavioral ones it names', async () => {
  const all = Object.entries(QUESTION_INFO)
  expect(all.flatMap(([, xs]) => xs)).toHaveLength(1852)
  for (const [section, xs] of all)
    for (const x of xs) {
      expect('variants' in x).toBe(false)
      expect('q' in x).toBe(section.startsWith('bh-'))
    }
  expect(wordingOf(questionByNumber('BEH-1'))).toMatch(/\w/)
  expect(wordingOf(questionByNumber('ACC-1'))).toBeUndefined()
  // Home's level and next step work from them as they are.
  const ready = readiness('Investment Banking', currentProgress())
  expect(ready.card.topics.flatMap((t) => t.always).length).toBeGreaterThan(0)
  // Home's story milestones quote their questions: all behavioral but the signature piece, a
  // technical question that goes by its name until the wordings load.
  const quoted = () =>
    milestones('Investment Banking', currentProgress()).flatMap((m) =>
      m.number ? [[m.detail, `Nail “${wordingOf(questionByNumber(m.number))}”`]] : [],
    )
  expect(quoted().filter(([detail, whole]) => detail !== whole)).toEqual([
    ['Nail “A deal you’ve followed”', 'Nail “undefined”'],
  ])

  // The wording goes onto the same objects when a page that shows questions loads it.
  const before = questionByNumber('ACC-1')
  const text = await import('./questionText')
  expect(text.questionByNumber('ACC-1')).toBe(before)
  expect(wordingOf(before)).toBe(text.questionByNumber('ACC-1').q)
  expect(text.questionByNumber('ACC-1').variants?.length).toBeGreaterThan(0)
  for (const xs of Object.values(text.QUESTION_INFO)) for (const x of xs) expect(x.q).toMatch(/\w/)
  expect(quoted().filter(([detail, whole]) => detail !== whole)).toEqual([])
})
