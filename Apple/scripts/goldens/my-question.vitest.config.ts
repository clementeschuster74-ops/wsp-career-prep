import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixture for the native Add / Edit question sheet's parity test
// (Apple/Tests/MyQuestionSheetTests.swift) from the web dialog itself, rendered in jsdom. Kept out
// of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/my-question.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/my-question.goldens.tsx'],
    environment: 'jsdom',
    globals: true,
    setupFiles: './src/test/setup.ts',
  },
})
