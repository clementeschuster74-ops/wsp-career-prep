import { readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
import { loadQuestionBankRetrieval } from '../../../runtime/coach/scripts/question-bank-retrieval.mjs'
import {
  normalizeGeneratedCoachThreadTitle,
  provisionalCoachThreadTitle,
} from '../../../runtime/coach/src/features/coach/coachTitleContract.js'

// Real outputs of the Coach server's own question index (runtime/coach: the canonical contexts it
// requires byte for byte in a `/coach-api/coach` request) and its title rules, for
// Apple/Tests/CoachWorkspaceTests.swift. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/coach-api.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

test('coach api goldens', async () => {
  const retrieval = await loadQuestionBankRetrieval()
  const manifest = JSON.parse(
    readFileSync(
      fileURLToPath(
        new URL('../../../runtime/coach/src/data/questionBankManifest.generated.json', import.meta.url),
      ),
      'utf8',
    ),
  )
  const ids: string[] = manifest.ids
  const hidden = ids.map((id) => retrieval.createContexts([{ questionId: id }], { answerAccess: 'hidden' })[0])
  // Every 25th question, and every question whose text needs JSON escapes or has trailing spaces.
  const tricky = (x: { prompt: string; answer?: string; mustHit?: string }) =>
    /["\\\u0000-\u0009\u000b-\u001f]|[\t ]\n|\s$/.test(`${x.prompt}${x.answer ?? ''}${x.mustHit ?? ''}`)
  const revealed = ids
    .map((id) =>
      retrieval.createContexts([{ questionId: id }], {
        answerAccess: 'revealed',
        validatedRevealedQuestionIds: [id],
      })[0],
    )
    .filter((x, i) => i % 25 === 0 || tricky(x))
  const titles = [
    'What is WACC?',
    '  Walk me\n through   a DCF, step by step please, with the key formulas  ',
    'Explain enterprise value versus equity value for a company with lots of cash',
    'Supercalifragilisticexpialidociousandmore words',
    '\u0007\u0007',
    'Épargne 😀 and how it flows through the three statements quickly',
  ].map((text) => ({ text, provisional: provisionalCoachThreadTitle(text) }))
  const generated = [
    ['DCF Walkthrough', 'Walk me through a DCF'],
    ['Walk me through a DCF', 'Walk me through a DCF.'],
    ['Enterprise Value Versus Equity Value Bridge Basics', 'EV?'],
    ['WACC basics.', 'What is WACC?'],
    ['"Quoted"', 'x'],
    ['  Casual   Coach Greeting ', 'hi'],
    ['…', 'x'],
    ['Abcdefghijklmnopqrstuvwxyzabcdefghij', 'x'],
  ].map(([value, first]) => ({ value, first, title: normalizeGeneratedCoachThreadTitle(value, first) }))
  // The Books authority the server requires in every turn's Books "no match".
  const bookAuthority = JSON.parse(
    readFileSync(fileURLToPath(new URL('../../../coach/book-authority.json', import.meta.url)), 'utf8'),
  )
  out('coach-api.json', {
    catalogVersion: manifest.catalogVersion,
    bookAuthority,
    hidden,
    revealed,
    titles,
    generated,
  })
})
