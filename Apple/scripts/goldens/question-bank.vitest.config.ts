import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixture for the native Question Bank list (Apple/Tests/QuestionBankTests.swift)
// from the web code itself: QuestionBank.tsx rendering its list views and where each of its controls
// goes. Kept out of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/question-bank.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/question-bank.goldens.tsx'],
    environment: 'jsdom',
    globals: true,
  },
})
